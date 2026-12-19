// AWPrefsController.m

#import "AWPrefsController.h"
#import "AWDocument.h"
#import "AWCommon.h"
#import "AWFrameView.h"
#import "AWBackup.h"

// 選べる行間（ポイント）
static const int kSpacings[] = { 0, 2, 4, 6, 8, 10, 12, 16, 20 };
#define AW_SPACING_COUNT (sizeof(kSpacings) / sizeof(kSpacings[0]))
// 字間の選択肢（0.1 pt 単位）
static const int kLetterSpacings[] = { 0, 5, 10, 15, 20, 30 };
#define AW_LETTER_SPACING_COUNT (sizeof(kLetterSpacings) / sizeof(kLetterSpacings[0]))

// フォントパネルを動かしている間、何度も書式を作り直さないための待ち時間（秒）
#define AW_APPLY_DELAY 0.3

static AWPrefsController *sShared = nil;

// 押しボタンを作る
static NSButton *AWMakeButton(NSRect frame, NSString *title, id target, SEL action)
{
    NSButton *button = [[[NSButton alloc] initWithFrame:frame] autorelease];
    [button setBezelStyle:NSRoundedBezelStyle];
    [button setTitle:title];
    [button setTarget:target];
    [button setAction:action];
    return button;
}

// フォルダを選ぶ画面。選んだフォルダ（やめたら nil）
static NSString *AWChooseFolder(NSString *message, NSString *start)
{
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    [panel setCanChooseFiles:NO];
    [panel setCanChooseDirectories:YES];
    [panel setCanCreateDirectories:YES];
    [panel setAllowsMultipleSelection:NO];
    [panel setPrompt:AWStr("このフォルダにする")];
    [panel setMessage:message];
    if ([panel runModalForDirectory:start file:nil types:nil] != NSOKButton) {
        return nil;
    }
    return [[panel filenames] objectAtIndex:0];
}

// 文字だけのラベルを作る
static NSTextField *AWMakeLabel(NSRect frame, NSString *text, NSTextAlignment alignment)
{
    NSTextField *label = [[[NSTextField alloc] initWithFrame:frame] autorelease];
    [label setEditable:NO];
    [label setSelectable:NO];
    [label setBordered:NO];
    [label setDrawsBackground:NO];
    [label setAlignment:alignment];
    [label setStringValue:text];
    return label;
}

@interface AWPrefsController (Private)
- (NSFont *)currentFont;
- (void)updateControls;
- (void)applyLater;
- (void)apply;
@end

@implementation AWPrefsController

+ (AWPrefsController *)sharedController
{
    if (sShared == nil) {
        sShared = [[AWPrefsController alloc] init];
    }
    return sShared;
}

- (id)init
{
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 480, 352)
                                                   styleMask:(NSTitledWindowMask | NSClosableWindowMask)
                                                     backing:NSBackingStoreBuffered
                                                       defer:YES];
    self = [super initWithWindow:window];
    [window release];
    if (self == nil) {
        return nil;
    }

    [window setTitle:AWStr("環境設定")];
    [window setDelegate:(id)self];
    [window center];
    NSView *content = [window contentView];

    // フォントの行
    [content addSubview:AWMakeLabel(NSMakeRect(15, 310, 75, 17), AWStr("フォント："), NSRightTextAlignment)];
    fontLabel = AWMakeLabel(NSMakeRect(95, 310, 260, 17), @"", NSLeftTextAlignment);
    [content addSubview:fontLabel];

    NSButton *fontButton = [[NSButton alloc] initWithFrame:NSMakeRect(370, 300, 96, 32)];
    [fontButton setBezelStyle:NSRoundedBezelStyle];
    [fontButton setTitle:AWStr("変更…")];
    [fontButton setTarget:self];
    [fontButton setAction:@selector(chooseFont:)];
    [content addSubview:fontButton];
    [fontButton release];

    // 行間の行
    [content addSubview:AWMakeLabel(NSMakeRect(15, 274, 75, 17), AWStr("行間："), NSRightTextAlignment)];
    spacingPopup = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(92, 268, 100, 26) pullsDown:NO];
    unsigned int i;
    for (i = 0; i < AW_SPACING_COUNT; i++) {
        [spacingPopup addItemWithTitle:[NSString stringWithFormat:@"%d pt", kSpacings[i]]];
        [[spacingPopup lastItem] setTag:kSpacings[i]];
    }
    [spacingPopup setTarget:self];
    [spacingPopup setAction:@selector(spacingChanged:)];
    [content addSubview:spacingPopup];
    [spacingPopup release];

    [spacingPopup setToolTip:AWStr("行と行のすき間")];

    // 字間（字と字のすき間）。原稿用紙のマス目を出すときに、マスに余裕を持たせられる
    [content addSubview:AWMakeLabel(NSMakeRect(198, 274, 62, 17), AWStr("字間："), NSRightTextAlignment)];
    letterSpacingPopup = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(262, 268, 100, 26) pullsDown:NO];
    for (i = 0; i < AW_LETTER_SPACING_COUNT; i++) {
        // tag は 0.1 pt 単位（0.5 pt を整数でしまうため）
        [letterSpacingPopup addItemWithTitle:(kLetterSpacings[i] % 10 == 0)
                                ? [NSString stringWithFormat:@"%d pt", kLetterSpacings[i] / 10]
                                : [NSString stringWithFormat:@"%d.%d pt", kLetterSpacings[i] / 10, kLetterSpacings[i] % 10]];
        [[letterSpacingPopup lastItem] setTag:kLetterSpacings[i]];
    }
    [letterSpacingPopup setTarget:self];
    [letterSpacingPopup setAction:@selector(letterSpacingChanged:)];
    [letterSpacingPopup setToolTip:AWStr("字と字のすき間（原稿用紙のマス目も、この分だけ広がる）")];
    [content addSubview:letterSpacingPopup];
    [letterSpacingPopup release];

    // 紙の色と余白
    [content addSubview:AWMakeLabel(NSMakeRect(15, 240, 75, 17), AWStr("紙の色："), NSRightTextAlignment)];
    paperPopup = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(92, 234, 104, 26) pullsDown:NO];
    [paperPopup addItemsWithTitles:[NSArray arrayWithObjects:AWStr("白"), AWStr("生成り"), AWStr("薄緑"),
                                                             AWStr("夜（紺）"), nil]];
    [paperPopup setToolTip:AWStr("「夜（紺）」は紺の地に生成りの文字。暗い部屋で目が疲れにくい")];
    [paperPopup setTarget:self];
    [paperPopup setAction:@selector(appearanceChanged:)];
    [content addSubview:paperPopup];
    [paperPopup release];
    [content addSubview:AWMakeLabel(NSMakeRect(198, 240, 62, 17), AWStr("余白："), NSRightTextAlignment)];
    marginPopup = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(262, 234, 100, 26) pullsDown:NO];
    [marginPopup addItemsWithTitles:[NSArray arrayWithObjects:AWStr("狭い"), AWStr("ふつう"), AWStr("広い"), nil]];
    [marginPopup setTarget:self];
    [marginPopup setAction:@selector(appearanceChanged:)];
    [content addSubview:marginPopup];
    [marginPopup release];

    // 右端の「重なった紙」（枠を自分で描く 10.10 以降だけ）
    if ([AWFrameView isSupported]) {
        pageEdgesCheck = [[NSButton alloc] initWithFrame:NSMakeRect(370, 238, 105, 18)];
        [pageEdgesCheck setButtonType:NSSwitchButton];
        [pageEdgesCheck setTitle:AWStr("紙の重なり")];
        [pageEdgesCheck setToolTip:AWStr("ウインドウの右端に、重なった紙を描く（原稿が長くなると厚くなる）")];
        [pageEdgesCheck setTarget:self];
        [pageEdgesCheck setAction:@selector(appearanceChanged:)];
        [content addSubview:pageEdgesCheck];
        [pageEdgesCheck release];
    }

    // 原稿用紙のマス目（本文の後ろに薄く敷く）
    [content addSubview:AWMakeLabel(NSMakeRect(15, 206, 75, 17), AWStr("罫線："), NSRightTextAlignment)];
    gridPopup = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(92, 200, 170, 26) pullsDown:NO];
    [gridPopup addItemsWithTitles:[NSArray arrayWithObjects:AWStr("なし"), AWStr("原稿用紙（薄茶）"),
                                                            AWStr("原稿用紙（薄緑）"), nil]];
    [gridPopup setTarget:self];
    [gridPopup setAction:@selector(appearanceChanged:)];
    [content addSubview:gridPopup];
    [gridPopup release];
    NSTextField *gridNote = AWMakeLabel(NSMakeRect(270, 206, 200, 17), AWStr("本文の後ろに薄くマス目を敷く"), NSLeftTextAlignment);
    [gridNote setTextColor:[NSColor grayColor]];
    [gridNote setFont:[NSFont systemFontOfSize:11.0]];
    [content addSubview:gridNote];

    // 見出し一覧・原稿一覧・カードの字の大きさ（新しい Mac の細かい画面では 12 ポイントが小さく見えるため。2026-12-18）
    [content addSubview:AWMakeLabel(NSMakeRect(15, 172, 75, 17), AWStr("一覧の字："), NSRightTextAlignment)];
    paneFontPopup = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(92, 166, 170, 26) pullsDown:NO];
    [paneFontPopup addItemsWithTitles:[NSArray arrayWithObjects:AWStr("標準（12 pt）"), AWStr("大きめ（13 pt）"),
                                                                AWStr("もっと大きく（14 pt）"), AWStr("特大（16 pt）"), nil]];
    [paneFontPopup setTarget:self];
    [paneFontPopup setAction:@selector(appearanceChanged:)];
    [content addSubview:paneFontPopup];
    [paneFontPopup release];
    NSTextField *paneNote = AWMakeLabel(NSMakeRect(270, 172, 200, 17), AWStr("見出し一覧・原稿一覧・カード"), NSLeftTextAlignment);
    [paneNote setTextColor:[NSColor grayColor]];
    [paneNote setFont:[NSFont systemFontOfSize:11.0]];
    [content addSubview:paneNote];

    // バックアップ
    NSBox *line = [[NSBox alloc] initWithFrame:NSMakeRect(15, 150, 450, 1)];
    [line setBoxType:NSBoxSeparator];
    [content addSubview:line];
    [line release];
    NSTextField *backupTitle = AWMakeLabel(NSMakeRect(15, 124, 440, 17),
                                           AWStr("バックアップ（3 分ごと・日付つきのコピーを 5 つ残す）"), NSLeftTextAlignment);
    [backupTitle setFont:[NSFont boldSystemFontOfSize:12.0]];
    [content addSubview:backupTitle];

    [content addSubview:AWMakeLabel(NSMakeRect(15, 96, 75, 17), AWStr("保存先："), NSRightTextAlignment)];
    backupLabel = AWMakeLabel(NSMakeRect(95, 96, 270, 17), @"", NSLeftTextAlignment);
    [[backupLabel cell] setLineBreakMode:NSLineBreakByTruncatingMiddle];
    [content addSubview:backupLabel];
    [content addSubview:AWMakeButton(NSMakeRect(370, 86, 96, 32), AWStr("変更…"),
                                     self, @selector(chooseBackupFolder:))];

    [content addSubview:AWMakeLabel(NSMakeRect(15, 62, 75, 17), AWStr("もう1か所："), NSRightTextAlignment)];
    extraLabel = AWMakeLabel(NSMakeRect(95, 62, 190, 17), @"", NSLeftTextAlignment);
    [[extraLabel cell] setLineBreakMode:NSLineBreakByTruncatingMiddle];
    [content addSubview:extraLabel];
    [content addSubview:AWMakeButton(NSMakeRect(290, 52, 84, 32), AWStr("選ぶ…"),
                                     self, @selector(chooseExtraFolder:))];
    [content addSubview:AWMakeButton(NSMakeRect(370, 52, 96, 32), AWStr("やめる"),
                                     self, @selector(clearExtraFolder:))];

    // 標準に戻すボタン（フォントと行間だけ）
    NSButton *resetButton = [[NSButton alloc] initWithFrame:NSMakeRect(12, 10, 220, 32)];
    [resetButton setBezelStyle:NSRoundedBezelStyle];
    [resetButton setTitle:AWStr("見た目を標準に戻す")];
    [resetButton setTarget:self];
    [resetButton setAction:@selector(resetToDefaults:)];
    [content addSubview:resetButton];
    [resetButton release];

    [self updateControls];
    return self;
}

- (void)showWindow:(id)sender
{
    [self updateControls];
    [super showWindow:sender];
}

- (NSFont *)currentFont
{
    return [[AWDocument defaultTextAttributes] objectForKey:NSFontAttributeName];
}

// 画面の表示を今の設定に合わせる
- (void)updateControls
{
    NSFont *font = [self currentFont];
    [fontLabel setStringValue:[NSString stringWithFormat:@"%@  %g pt",
                                  [font displayName], [font pointSize]]];

    int spacing = (int)([[NSUserDefaults standardUserDefaults] floatForKey:AW_KEY_LINE_SPACING] + 0.5);
    int index = [spacingPopup indexOfItemWithTag:spacing];
    if (index < 0) {
        // 一覧にない値（設定ファイルを直接書き換えた場合など）は項目を足して表示する
        [spacingPopup addItemWithTitle:[NSString stringWithFormat:@"%d pt", spacing]];
        [[spacingPopup lastItem] setTag:spacing];
        index = [spacingPopup numberOfItems] - 1;
    }
    [spacingPopup selectItemAtIndex:index];
    int letter = (int)([[NSUserDefaults standardUserDefaults] floatForKey:AW_KEY_LETTER_SPACING] * 10 + 0.5);
    index = [letterSpacingPopup indexOfItemWithTag:letter];
    [letterSpacingPopup selectItemAtIndex:(index >= 0) ? index : 0];
    [paperPopup selectItemAtIndex:[[NSUserDefaults standardUserDefaults] integerForKey:AW_KEY_PAPER_COLOR]];
    [marginPopup selectItemAtIndex:[[NSUserDefaults standardUserDefaults] integerForKey:AW_KEY_TEXT_MARGIN]];
    [gridPopup selectItemAtIndex:[[NSUserDefaults standardUserDefaults] integerForKey:AW_KEY_GRID_LINES]];
    [pageEdgesCheck setState:[[NSUserDefaults standardUserDefaults] boolForKey:AW_KEY_PAGE_EDGES] ? NSOnState : NSOffState];
    [paneFontPopup selectItemAtIndex:[[NSUserDefaults standardUserDefaults] integerForKey:AW_KEY_PANE_FONT]];

    // バックアップの保存先（ホームは「~」で短く出す）
    [backupLabel setStringValue:[[AWBackup folder] stringByAbbreviatingWithTildeInPath]];
    NSString *extra = [AWBackup extraFolder];
    [extraLabel setStringValue:(extra != nil) ? [extra stringByAbbreviatingWithTildeInPath]
                                              : AWStr("（なし）USB メモリなどを選ぶと、そこにもコピーします")];
    [extraLabel setTextColor:(extra != nil) ? [NSColor blackColor] : [NSColor grayColor]];
}

- (IBAction)chooseBackupFolder:(id)sender
{
    NSString *folder = AWChooseFolder(AWStr("バックアップを入れるフォルダを選んでください。"), [AWBackup folder]);
    if (folder != nil) {
        [[NSUserDefaults standardUserDefaults] setObject:folder forKey:AW_KEY_BACKUP_FOLDER];
        [self updateControls];
    }
}

- (IBAction)chooseExtraFolder:(id)sender
{
    NSString *folder = AWChooseFolder(AWStr("バックアップをもう 1 か所に残すフォルダを選んでください（USB メモリなど）。"),
                                      [AWBackup extraFolder]);
    if (folder != nil) {
        [[NSUserDefaults standardUserDefaults] setObject:folder forKey:AW_KEY_BACKUP_EXTRA_FOLDER];
        [self updateControls];
    }
}

- (IBAction)clearExtraFolder:(id)sender
{
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:AW_KEY_BACKUP_EXTRA_FOLDER];
    [self updateControls];
}

#pragma mark フォント

// 「変更…」ボタン：Mac 標準のフォントパネルを出す
- (IBAction)chooseFont:(id)sender
{
    NSFontManager *manager = [NSFontManager sharedFontManager];
    [[self window] makeFirstResponder:nil];   // 選んだフォントがこのウインドウに届くように
    [manager setSelectedFont:[self currentFont] isMultiple:NO];
    [manager orderFrontFontPanel:self];
}

// フォントパネルでフォントや大きさが選ばれると呼ばれる
- (void)changeFont:(id)sender
{
    NSFont *newFont = [sender convertFont:[self currentFont]];
    if (newFont == nil) {
        return;
    }
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud setObject:[newFont fontName] forKey:AW_KEY_FONT_NAME];
    [ud setFloat:[newFont pointSize] forKey:AW_KEY_FONT_SIZE];
    [fontLabel setStringValue:[NSString stringWithFormat:@"%@  %g pt",
                                  [newFont displayName], [newFont pointSize]]];
    [self applyLater];
}

#pragma mark 行間・字間・標準に戻す

- (IBAction)letterSpacingChanged:(id)sender
{
    float spacing = (float)[[letterSpacingPopup selectedItem] tag] / 10.0f;
    [[NSUserDefaults standardUserDefaults] setFloat:spacing forKey:AW_KEY_LETTER_SPACING];
    [self apply];
}

- (IBAction)spacingChanged:(id)sender
{
    float spacing = (float)[[spacingPopup selectedItem] tag];
    [[NSUserDefaults standardUserDefaults] setFloat:spacing forKey:AW_KEY_LINE_SPACING];
    [self apply];
}

// 紙の色・余白を変えた（すぐに開いているウインドウへ反映する）
- (IBAction)appearanceChanged:(id)sender
{
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    BOOL wasNight = [AWDocument isNightPaper];
    [ud setInteger:[paperPopup indexOfSelectedItem] forKey:AW_KEY_PAPER_COLOR];
    [ud setInteger:[marginPopup indexOfSelectedItem] forKey:AW_KEY_TEXT_MARGIN];
    [ud setInteger:[gridPopup indexOfSelectedItem] forKey:AW_KEY_GRID_LINES];
    [ud setInteger:[paneFontPopup indexOfSelectedItem] forKey:AW_KEY_PANE_FONT];
    if (pageEdgesCheck != nil) {
        [ud setBool:([pageEdgesCheck state] == NSOnState) forKey:AW_KEY_PAGE_EDGES];
    }
    [AWDocument appearanceDidChange];
    // 夜とふだんを切り替えたときだけ、文字の色も塗り直す（本文全体の書式を付け直すので、少し時間がかかる）
    if (wasNight != [AWDocument isNightPaper]) {
        [self apply];
    }
}

- (IBAction)resetToDefaults:(id)sender
{
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud removeObjectForKey:AW_KEY_FONT_NAME];   // 消すと初期値（registerDefaults の値）に戻る
    [ud removeObjectForKey:AW_KEY_FONT_SIZE];
    [ud removeObjectForKey:AW_KEY_LINE_SPACING];
    [ud removeObjectForKey:AW_KEY_LETTER_SPACING];
    [ud removeObjectForKey:AW_KEY_PAPER_COLOR];
    [ud removeObjectForKey:AW_KEY_TEXT_MARGIN];
    [ud removeObjectForKey:AW_KEY_GRID_LINES];
    [ud removeObjectForKey:AW_KEY_PANE_FONT];
    [ud removeObjectForKey:AW_KEY_PAGE_EDGES];
    [AWDocument appearanceDidChange];
    [self apply];
    [self updateControls];
    [[NSFontManager sharedFontManager] setSelectedFont:[self currentFont] isMultiple:NO];
}

#pragma mark 開いている原稿に反映する

// フォントパネルの大きさのつまみを動かすと何度も呼ばれるので、止まってから反映する
- (void)applyLater
{
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(apply) object:nil];
    [self performSelector:@selector(apply) withObject:nil afterDelay:AW_APPLY_DELAY];
}

- (void)apply
{
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(apply) object:nil];
    [AWDocument textAttributesDidChange];
}

@end
