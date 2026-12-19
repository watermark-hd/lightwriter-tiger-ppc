// AWWindowController.m

#import "AWWindowController.h"
#import "AWDocument.h"
#import "AWOutlineParser.h"
#import "AWOutlineController.h"
#import "AWHeading.h"
#import "AWCardController.h"
#import "AWCardStore.h"
#import "AWCardLinker.h"
#import "AWCommon.h"
#import "AWPaneHeader.h"
#import "AWDiary.h"
#import "AWDocxExporter.h"
#import "AWRtfExporter.h"
#import "AWGenkoView.h"
#import "AWFocusWindow.h"
#import "AWTextView.h"
#import "AWVerticalView.h"
#import "AWFileList.h"
#import "AWQuickOpen.h"
#import "AWFocusHighlighter.h"
#import "AWFrameView.h"

// 入力が止まってから見出し一覧を更新するまでの待ち時間（秒）
#define AW_OUTLINE_DELAY   0.5
// 下の欄の高さ
#define AW_STATUS_HEIGHT   26.0
// ページ番号の数え方（1 行 40 字、30 行で 1 ページ。A4 の書類・応募原稿でよく使う形）
#define AW_PAGE_CHARS      40
#define AW_PAGE_LINES      30
// 英語の表示では、英米の原稿でふつうの「250 語で 1 ページ」で数える
#define AW_PAGE_WORDS      250

// ページ番号の表の 1 段落分
typedef struct {
    unsigned int start;       // 段落の始まりの位置
    unsigned int linesBefore; // それより前の行数（英語の表示では、それより前の単語数）
} AWPageEntry;

// 集中モードで本文を並べる幅（字数）。原稿用紙の 1 行より少し長め
#define AW_FOCUS_COLUMN_CHARS 40

// メタル調のウインドウでは、何も描いていない部分をつまむとウインドウが動く。
// 欄の区切りをつまんだときは、ウインドウではなく区切りが動くようにする
@interface AWSplitView : NSSplitView
@end
@implementation AWSplitView
- (BOOL)mouseDownCanMoveWindow
{
    return NO;
}

// 仕切りも枠と同じ色にそろえる（夜は紺に）。古い OS ではメタルの地のまま
- (void)drawDividerInRect:(NSRect)rect
{
    if ([AWFrameView isSupported]) {
        [[AWDocument frameColor] set];
        NSRectFill(rect);
        // つまむ所の目印の小さな丸
        float size = 5.0f;
        [[AWDocument frameLineColor] set];
        [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(NSMidX(rect) - size / 2, NSMidY(rect) - size / 2,
                                                           size, size)] fill];
        return;
    }
    [super drawDividerInRect:rect];
}
@end

// 欄の最小の幅
#define AW_PANE_MIN_WIDTH  80.0
#define AW_TEXT_MIN_WIDTH  200.0

// 設定（NSUserDefaults）の名前
#define AW_KEY_OUTLINE_VISIBLE @"AWOutlineVisible"
#define AW_KEY_CARD_VISIBLE    @"AWCardVisible"
#define AW_KEY_OUTLINE_WIDTH   @"AWOutlineWidth"
#define AW_KEY_CARD_WIDTH      @"AWCardWidth"
#define AW_KEY_LEFT_MODE       @"AWLeftPaneMode"   // 左の欄に出す一覧（0 見出し、1 原稿）
#define AW_KEY_TYPEWRITER      @"AWTypewriter"     // タイプライター風スクロール（打っている行を画面の真ん中に）
#define AW_KEY_VERTICAL_LAYOUT @"AWVerticalLayout" // 縦書きで書く（10.7 以降だけ）
#define AW_KEY_VERTICAL_CHARS  @"AWVerticalChars"  // 縦書きの 1 行の字数（0 なら制限しない）

// 数字を 3 桁ごとにカンマで区切る（例：12345 → 12,345）
static NSString *AWFormatNumber(unsigned int n)
{
    NSMutableString *s = [NSMutableString stringWithFormat:@"%u", n];
    int i;
    for (i = (int)[s length] - 3; i > 0; i -= 3) {
        [s insertString:@"," atIndex:i];
    }
    return s;
}

@interface AWWindowController (Private)
- (void)buildContentView;
- (NSView *)makeTextPaneWithFrame:(NSRect)frame;
- (NSView *)makeOutlinePaneWithFrame:(NSRect)frame;
- (NSButton *)makeToggleButtonWithTitle:(NSString *)title x:(float)x action:(SEL)action toolTip:(NSString *)toolTip;
- (void)layoutPanes;
- (void)saveLayoutDefaults;
- (void)attachTextStorage;
- (void)textStorageDidChange:(NSNotification *)notification;
- (void)setShortName:(NSString *)name ofHeading:(AWHeading *)heading;
- (NSIndexSet *)namedHeadingLocations;
- (void)textAttributesDidChange:(NSNotification *)notification;
- (void)appearanceDidChange:(NSNotification *)notification;
- (void)outlineTimerFired:(NSTimer *)timer;
- (void)updateHeadings;
- (void)updateStatus;
- (void)jumpToRange:(NSRange)range lineAtTop:(BOOL)lineAtTop;
- (void)showAddHeadingMenu:(id)sender;
- (void)addHeading:(id)sender;
- (void)replaceTextInRange:(NSRange)range withString:(NSString *)string;
- (void)updateHeadingFonts;
- (void)updatePageTable;
- (void)updateGoal;
- (void)goalButtonClicked:(id)sender;
- (unsigned int)pageAtLocation:(unsigned int)location;
- (void)prepareDiary;
- (void)performInitialDiaryJump;
- (void)selectCurrentDiaryDay;
- (void)modeChanged:(id)sender;
- (void)finishModeSwitch;
- (void)showExportPanel;
- (void)applyHeadingStyleInRange:(NSRange)range;
- (void)enterFocusMode;
- (void)exitFocusMode;
- (void)applyFocusLayout;
- (void)sheetWillBegin:(NSNotification *)notification;
- (unsigned int)firstVisibleCharacter;
- (void)scrollCharacterToTop:(unsigned int)location;
- (void)exitVerticalReading;
- (void)applyLeftMode;
- (void)leftModeChanged:(id)sender;
- (void)setLeftMode:(int)mode;
- (void)refreshFileList;
- (void)newFileButtonClicked:(id)sender;
- (void)closeNewFilePanel;
- (void)textDidScroll:(NSNotification *)notification;
- (void)updateTypewriterPadding;
- (void)centerCaretLine;
- (BOOL)writesVertically;
- (void)applyLayoutOrientation;
- (void)applyLineLength:(int)chars;
- (void)scrollLineOffsetToTop:(float)y;
- (float)lineOffsetOfCharacter:(unsigned int)location;
- (void)applyControlAppearance;
- (void)layoutFrame;
- (void)applyFrameAppearance;
- (void)textPaneDidResize:(NSNotification *)notification;
@end

@implementation AWWindowController

+ (void)initialize
{
    // 設定の初期値（初めて起動したとき）
    NSDictionary *defaults = [NSDictionary dictionaryWithObjectsAndKeys:
                                 [NSNumber numberWithBool:YES], AW_KEY_OUTLINE_VISIBLE,
                                 [NSNumber numberWithBool:YES], AW_KEY_CARD_VISIBLE,
                                 [NSNumber numberWithFloat:180.0], AW_KEY_OUTLINE_WIDTH,
                                 [NSNumber numberWithFloat:240.0], AW_KEY_CARD_WIDTH,
                                 [NSNumber numberWithInt:0], AW_KEY_LEFT_MODE,
                                 [NSNumber numberWithInt:AW_FOCUS_NONE], AW_KEY_FOCUS_MODE,
                                 [NSNumber numberWithBool:NO], AW_KEY_TYPEWRITER,
                                 [NSNumber numberWithBool:NO], AW_KEY_VERTICAL_LAYOUT,
                                 [NSNumber numberWithInt:40], AW_KEY_VERTICAL_CHARS,
                                 nil];
    [[NSUserDefaults standardUserDefaults] registerDefaults:defaults];
}

- (id)init
{
    // 画面に収まる大きさで作る（iBook は 1024×768）
    NSRect screen = [[NSScreen mainScreen] visibleFrame];
    float width = MIN(980.0, screen.size.width - 20.0);
    float height = MIN(700.0, screen.size.height - 20.0);
    NSRect frame = NSMakeRect(0, 0, width, height);

    // NSTexturedBackgroundWindowMask：Tiger の「メタル」のウインドウ（iTunes や Safari と同じ。下の角が丸くなる）。
    // 10.5 以降では、灰色のなめらかな濃淡のウインドウになる
    unsigned int style = NSTitledWindowMask | NSClosableWindowMask
                       | NSMiniaturizableWindowMask | NSResizableWindowMask
                       | NSTexturedBackgroundWindowMask;
    NSWindow *window = [[NSWindow alloc] initWithContentRect:frame
                                                   styleMask:style
                                                     backing:NSBackingStoreBuffered
                                                       defer:YES];
    self = [super initWithWindow:window];
    [window release];

    if (self != nil) {
        NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
        outlineVisible = [ud boolForKey:AW_KEY_OUTLINE_VISIBLE];
        cardVisible = [ud boolForKey:AW_KEY_CARD_VISIBLE];
        outlineWidth = [ud floatForKey:AW_KEY_OUTLINE_WIDTH];
        cardWidth = [ud floatForKey:AW_KEY_CARD_WIDTH];
        leftMode = ([ud integerForKey:AW_KEY_LEFT_MODE] == 1) ? 1 : 0;

        [window setMinSize:NSMakeSize(500, 300)];
        [window setDelegate:(id)self];
        [window center];
        [self buildContentView];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [outlineTimer invalidate];
    [outlineTimer release];
    [outlineController detach];
    [outlineController release];
    [namesStore release];
    [diaryHeadings release];
    [cardController detach];
    [cardController release];
    [fileListController detach];
    [fileListController release];
    [quickOpen setDelegate:nil];
    [quickOpen release];
    [focusHighlighter detach];
    [focusHighlighter release];
    [outlinePane release];
    [cardPane release];
    [textPane release];
    [readingView release];
    [regularFont release];
    [boldFont release];
    [pageTable release];
    [super dealloc];
}

- (NSTextView *)textView
{
    return textView;
}

// 書類が結びつけられたら、書類の本文を表示する
- (void)setDocument:(NSDocument *)document
{
    [super setDocument:document];
    if (document != nil) {
        [cardController setDocument:(AWDocument *)document];   // 本文より先に（本文をつなぐと結びつき先の表示を更新するため）
        [self attachTextStorage];
    }
}

#pragma mark 画面の組み立て

- (void)buildContentView
{
    NSView *content = [[self window] contentView];
    NSRect bounds = [content bounds];

    // 新しい macOS では、いちばん後ろに枠と「重なった紙」を描く部品を敷く
    if ([AWFrameView isSupported]) {
        frameView = [[AWFrameView alloc] initWithFrame:bounds];
        [frameView setAutoresizingMask:(NSViewWidthSizable | NSViewHeightSizable)];
        [content addSubview:frameView];
        [frameView release];   // content が持つ
    }

    // 3 つの欄を並べる NSSplitView（下の欄の分だけ上にずらす）
    NSRect splitFrame = NSMakeRect(0, AW_STATUS_HEIGHT,
                                   bounds.size.width, bounds.size.height - AW_STATUS_HEIGHT);
    splitView = [[AWSplitView alloc] initWithFrame:splitFrame];
    [splitView setVertical:YES];   // 左右に並べる
    [splitView setDelegate:(id)self];
    [splitView setAutoresizingMask:(NSViewWidthSizable | NSViewHeightSizable)];

    NSRect paneFrame = NSMakeRect(0, 0, 200, splitFrame.size.height);

    outlineController = [[AWOutlineController alloc] init];
    [outlineController setDelegate:self];
    fileListController = [[AWFileListController alloc] init];
    [fileListController setDelegate:self];
    outlinePane = [[self makeOutlinePaneWithFrame:paneFrame] retain];
    cardController = [[AWCardController alloc] init];
    [cardController setDelegate:self];
    cardPane = [[cardController makeCardPaneWithFrame:paneFrame] retain];
    textPane = [[self makeTextPaneWithFrame:paneFrame] retain];

    [content addSubview:splitView];
    [splitView release];   // content が持つ

    // 下の欄はメタルの地のまま（区切り線は引かない。ウインドウの下の丸い角までひと続きに見せる）

    // 左端に「一覧」「カード」の切り替えボタン（当時の iTunes や Mail の左下のボタンのように）
    // 「一覧」は左の欄（見出し一覧・原稿一覧のどちらか）の表示／非表示
    outlineToggle = [self makeToggleButtonWithTitle:AWStr("一覧") x:6
                                             action:@selector(toggleOutlinePane:)
                                            toolTip:AWStr("見出し一覧・原稿一覧を表示／隠す（⌘⌥1・⌘⌥3）")];
    cardToggle = [self makeToggleButtonWithTitle:AWStr("カード") x:NSMaxX([outlineToggle frame]) - 4
                                          action:@selector(toggleCardPane:)
                                         toolTip:AWStr("カード欄を表示／隠す（⌘⌥2）")];

    // 右端に「文章｜日記」の切り替え
    modeControl = [[NSSegmentedControl alloc] initWithFrame:NSMakeRect(0, 2, 110, 22)];
    [modeControl setSegmentCount:2];
    [[modeControl cell] setControlSize:NSSmallControlSize];
    [modeControl setFont:[NSFont systemFontOfSize:11.0]];
    [modeControl setLabel:AWStr("文章") forSegment:0];
    [modeControl setLabel:AWStr("日記") forSegment:1];
    [modeControl setWidth:50 forSegment:0];
    [modeControl setWidth:50 forSegment:1];
    [modeControl sizeToFit];
    [modeControl setFrameOrigin:NSMakePoint(bounds.size.width - NSWidth([modeControl frame]) - 20, 2)];
    [modeControl setSelectedSegment:0];
    [modeControl setTarget:self];
    [modeControl setAction:@selector(modeChanged:)];
    [modeControl setAutoresizingMask:(NSViewMinXMargin | NSViewMaxYMargin)];
    [[modeControl cell] setToolTip:AWStr("文章と日記を切り替える") forSegment:0];
    [[modeControl cell] setToolTip:AWStr("文章と日記を切り替える") forSegment:1];
    [content addSubview:modeControl];
    [modeControl release];   // content が持つ

    // 目標字数の表示（「文章｜日記」の左）。目標が無いときは隠す
    float goalRight = NSMinX([modeControl frame]) - 10;
    goalLabel = [[NSTextField alloc] initWithFrame:NSMakeRect(goalRight - 150, 5, 150, 16)];
    [goalLabel setEditable:NO];
    [goalLabel setSelectable:NO];
    [goalLabel setBordered:NO];
    [goalLabel setDrawsBackground:NO];
    [goalLabel setFont:[NSFont systemFontOfSize:11.0]];
    [goalLabel setAlignment:NSRightTextAlignment];
    [goalLabel setAutoresizingMask:(NSViewMinXMargin | NSViewMaxYMargin)];
    [goalLabel setHidden:YES];
    [content addSubview:goalLabel];
    [goalLabel release];
    // Tiger 標準の青い進み具合の線（ぼかしなどの重い処理はなく、OS の部品なので軽い）
    goalBar = [[NSProgressIndicator alloc] initWithFrame:NSMakeRect(goalRight - 150 - 96, 5, 90, 14)];
    [goalBar setIndeterminate:NO];
    [goalBar setControlSize:NSSmallControlSize];
    [goalBar setMinValue:0];
    [goalBar setMaxValue:100];
    [goalBar setAutoresizingMask:(NSViewMinXMargin | NSViewMaxYMargin)];
    [goalBar setHidden:YES];
    [content addSubview:goalBar];
    [goalBar release];

    float statusX = NSMaxX([cardToggle frame]) + 10;
    statusField = [[NSTextField alloc] initWithFrame:NSMakeRect(statusX, 5, NSMinX([goalBar frame]) - statusX - 8, 16)];
    [statusField setEditable:NO];
    [statusField setSelectable:NO];
    [statusField setBordered:NO];
    [statusField setDrawsBackground:NO];
    [statusField setFont:[NSFont systemFontOfSize:11.0]];
    [statusField setTextColor:[NSColor darkGrayColor]];
    [statusField setAutoresizingMask:(NSViewWidthSizable | NSViewMaxYMargin)];
    [statusField setStringValue:@""];
    [content addSubview:statusField];
    [statusField release];

    [self layoutFrame];
    [self applyFrameAppearance];
    [self layoutPanes];
    [[self window] setInitialFirstResponder:textView];
}

// 下の欄の切り替えボタン（押すたびに「へこんだ／戻った」が切り替わる）
- (NSButton *)makeToggleButtonWithTitle:(NSString *)title x:(float)x action:(SEL)action toolTip:(NSString *)toolTip
{
    // Aqua の丸いボタン（小さめ）。欄が出ているときは青く光った状態になる
    NSButton *button = [[NSButton alloc] initWithFrame:NSMakeRect(x, 1, 64, 24)];
    [button setBezelStyle:NSRoundedBezelStyle];
    [[button cell] setControlSize:NSSmallControlSize];
    [button setButtonType:NSPushOnPushOffButton];
    [button setFont:[NSFont systemFontOfSize:11.0]];
    [button setTitle:title];
    [button setTarget:self];
    [button setAction:action];
    [button setToolTip:toolTip];
    [button setAutoresizingMask:NSViewMaxYMargin];
    [[[self window] contentView] addSubview:button];
    [button release];   // contentView が持つ
    return button;
}

// 左の欄：上の帯（「見出し｜原稿」の切り替えと「追加＋」「新規＋」）の下に、見出し一覧か原稿一覧を置く。
// 2 つの一覧は重ねて置き、出さないほうを隠す（切り替えのたびに作り直さないので軽い）
- (NSView *)makeOutlinePaneWithFrame:(NSRect)frame
{
    NSView *pane = [[[NSView alloc] initWithFrame:frame] autorelease];
    float h = frame.size.height;

    leftHeader = [[AWPaneHeader alloc] initWithFrame:NSMakeRect(0, h - AW_PANE_HEADER_HEIGHT,
                                                                frame.size.width, AW_PANE_HEADER_HEIGHT)
                                               title:@""];
    addHeadingButton = [leftHeader addButtonWithTitle:AWStr("追加＋")
                        target:self
                        action:@selector(showAddHeadingMenu:)
                       toolTip:AWStr("カーソルのある場所に見出しを足す")];
    // 「新規＋」は「追加＋」と同じ場所に重ねて置き、原稿一覧のときだけ出す
    newFileButton = [leftHeader addButtonWithTitle:AWStr("新規＋")
                     target:self
                     action:@selector(newManuscript:)
                    toolTip:AWStr("このフォルダに新しい原稿を作る")];
    NSRect addFrame = [addHeadingButton frame];
    NSRect newFrame = [newFileButton frame];
    newFrame.origin.x = NSMaxX(addFrame) - newFrame.size.width;
    [newFileButton setFrame:newFrame];

    // 「見出し｜原稿」の切り替え（帯の左端。Tiger 標準の部品なので軽い）
    leftModeControl = [[NSSegmentedControl alloc] initWithFrame:NSMakeRect(4, 2, 100, 20)];
    [leftModeControl setSegmentCount:2];
    [[leftModeControl cell] setControlSize:NSSmallControlSize];
    [leftModeControl setFont:[NSFont systemFontOfSize:10.0]];
    [leftModeControl setLabel:AWStr("見出し") forSegment:0];
    [leftModeControl setLabel:AWStr("原稿") forSegment:1];
    [leftModeControl sizeToFit];
    [self applyControlAppearance];   // 夜は暗い地用の見た目に（10.10 以降）
    [[leftModeControl cell] setToolTip:AWStr("この原稿の見出し一覧（⌘⌥1）") forSegment:0];
    [[leftModeControl cell] setToolTip:AWStr("同じフォルダの原稿の一覧（⌘⌥3）") forSegment:1];
    [leftModeControl setTarget:self];
    [leftModeControl setAction:@selector(leftModeChanged:)];
    [leftModeControl setAutoresizingMask:NSViewMaxXMargin];
    [leftHeader addSubview:leftModeControl];
    [leftModeControl release];   // 帯が持つ

    [leftHeader setAutoresizingMask:(NSViewWidthSizable | NSViewMinYMargin)];   // 幅に合わせ、上にくっつく
    [pane addSubview:leftHeader];
    [leftHeader release];   // pane が持つ

    NSRect listFrame = NSMakeRect(0, 0, frame.size.width, MAX(0, h - AW_PANE_HEADER_HEIGHT));
    NSScrollView *list = [outlineController makeOutlinePaneWithFrame:listFrame];
    [list setAutoresizingMask:(NSViewWidthSizable | NSViewHeightSizable)];
    [pane addSubview:list];
    headingList = list;

    NSScrollView *files = [fileListController makeListWithFrame:listFrame];
    [files setAutoresizingMask:(NSViewWidthSizable | NSViewHeightSizable)];
    [pane addSubview:files];
    fileList = files;

    [self applyLeftMode];
    return pane;
}

// 左の欄に、今の一覧（見出し／原稿）を出す。日記では日付の一覧（見出し一覧）だけ
- (void)applyLeftMode
{
    int mode = diaryMode ? 0 : leftMode;
    [headingList setHidden:(mode != 0)];
    [fileList setHidden:(mode != 1)];
    [leftModeControl setHidden:diaryMode];
    [leftModeControl setSelectedSegment:mode];
    [leftHeader setTitle:diaryMode ? AWStr("日記") : @""];
    [addHeadingButton setHidden:(diaryMode || mode != 0)];
    [newFileButton setHidden:(diaryMode || mode != 1)];
    [leftHeader setNeedsDisplay:YES];
}

// 一覧を切り替える。隠したほうの一覧に入力先があれば、出したほうの一覧に移す
- (void)setLeftMode:(int)mode
{
    if (diaryMode) {
        mode = 0;
    }
    if (leftMode != mode) {
        leftMode = mode;
        [[NSUserDefaults standardUserDefaults] setInteger:leftMode forKey:AW_KEY_LEFT_MODE];
    }
    if (leftMode == 1) {
        [self refreshFileList];   // Finder で原稿が増えたかもしれないので読み直す
    }
    [self applyLeftMode];
    NSResponder *first = [[self window] firstResponder];
    NSView *hidden = (leftMode == 1) ? headingList : fileList;
    if ([first isKindOfClass:[NSView class]] && [(NSView *)first isDescendantOf:hidden]) {
        NSView *shown = (leftMode == 1) ? fileList : headingList;
        [[self window] makeFirstResponder:[(NSScrollView *)shown documentView]];
    }
}

// 帯の「見出し｜原稿」が押された
- (void)leftModeChanged:(id)sender
{
    [self setLeftMode:[leftModeControl selectedSegment]];
}

// 原稿一覧を作り直す（今の原稿のフォルダ）
- (void)refreshFileList
{
    if (diaryMode || fileListController == nil) {
        return;
    }
    NSString *folder = [self manuscriptFolder];
    [fileListController setFolder:folder currentPath:[[[self document] fileURL] path]];
    // どのフォルダの一覧かは、帯の「原稿」にマウスを置くと出す
    // （一覧そのものに出すと、マウスを置いたままのときに行の字に重なって読みにくいため）
    NSString *tip = [NSString stringWithFormat:@"%@\n%@", AWStr("同じフォルダの原稿の一覧（⌘⌥3）"),
                        [NSString stringWithFormat:AWStr("フォルダ：%@"), [folder stringByAbbreviatingWithTildeInPath]]];
    [[leftModeControl cell] setToolTip:tip forSegment:1];
}

// 本文欄
- (NSView *)makeTextPaneWithFrame:(NSRect)frame
{
    NSScrollView *scrollView = [[[AWTextScrollView alloc] initWithFrame:frame] autorelease];
    [scrollView setBorderType:NSNoBorder];
    [scrollView setHasVerticalScroller:YES];
    [scrollView setHasHorizontalScroller:NO];

    NSSize size = [scrollView contentSize];
    textView = [[AWTextView alloc] initWithFrame:NSMakeRect(0, 0, size.width, size.height)];
    [textView setMinSize:NSMakeSize(0.0, size.height)];
    [textView setMaxSize:NSMakeSize(FLT_MAX, FLT_MAX)];
    [textView setVerticallyResizable:YES];
    [textView setHorizontallyResizable:NO];
    [textView setAutoresizingMask:NSViewWidthSizable];
    [[textView textContainer] setContainerSize:NSMakeSize(size.width, FLT_MAX)];
    [[textView textContainer] setWidthTracksTextView:YES];
    // 紙の色と余白（環境設定。広めの余白と生成りの紙で、事務的でない落ち着いた画面にする）
    [textView setTextContainerInset:[AWDocument textInset]];
    [textView setBackgroundColor:[AWDocument paperColor]];
    [(AWTextView *)textView setGridColor:[AWDocument gridColor]];   // 原稿用紙のマス目（環境設定）
    [textView setInsertionPointColor:[AWDocument textColor]];
    [(AWTextView *)textView setThinText:[AWDocument isNightPaper]];   // 夜は字が太って見えないように       // カーソルの色（夜は生成り）
    [textView setSelectedTextAttributes:[NSDictionary dictionaryWithObject:[AWDocument selectionColor]
                                                                    forKey:NSBackgroundColorAttributeName]];

    // 書式なしテキストとして使う。日本語の長文で邪魔になる自動機能はオフ
    // （入力中のスペルチェックは「編集 ＞ スペル」で切り替える。英語の表示では最初からオン）
    [textView setRichText:NO];
    [textView setImportsGraphics:NO];
    [textView setUsesFontPanel:NO];
    [textView setUsesRuler:NO];
    [textView setContinuousSpellCheckingEnabled:[AWDocument spellCheckEnabled]];
    [textView setAllowsUndo:YES];
    [textView setUsesFindPanel:YES];
    [textView setTypingAttributes:[AWDocument defaultTextAttributes]];
    [textView setDelegate:(id)self];

    // 10.5 以降だけにある「必要な部分だけレイアウトする」機能。使える OS のときだけ有効にする
    NSLayoutManager *layoutManager = [textView layoutManager];
    if ([layoutManager respondsToSelector:@selector(setAllowsNonContiguousLayout:)]) {
        [layoutManager setValue:[NSNumber numberWithBool:YES] forKey:@"allowsNonContiguousLayout"];
    }

    [scrollView setDocumentView:textView];
    [textView release];   // scrollView が持つ

    // フォーカス（今の文・段落だけを濃く）。見えている部分のまわりにだけ色を付けるので、スクロールしたら付け直す
    focusHighlighter = [[AWFocusHighlighter alloc] initWithTextView:textView];
    [focusHighlighter setMode:[[NSUserDefaults standardUserDefaults] integerForKey:AW_KEY_FOCUS_MODE]];
    [[scrollView contentView] setPostsBoundsChangedNotifications:YES];
    [[scrollView contentView] setPostsFrameChangedNotifications:YES];
    // 型をはっきり書く（id のままだと、同じ名前の NSDistributedNotificationCenter の命令と区別できず警告が出る）
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:self
               selector:@selector(textDidScroll:)
                   name:NSViewBoundsDidChangeNotification
                 object:[scrollView contentView]];
    [center addObserver:self
               selector:@selector(textPaneDidResize:)
                   name:NSViewFrameDidChangeNotification
                 object:[scrollView contentView]];

    // スクロール時に「描いてある部分をずらしてコピー」しない。
    // Tiger では、裏で行の並べ直しが続いている間に速くスクロールすると、
    // コピーした部分と描き足した部分がずれて、文字が重なって見えることがあるため。
    [[scrollView contentView] setCopiesOnScroll:NO];
    return scrollView;
}

#pragma mark 欄の配置

// 新しい macOS：枠の太さの分だけ 3 つの欄を内側に寄せる（環境設定で紙の重なりを変えたときも呼ぶ）
- (void)layoutFrame
{
    if (frameView == nil) {
        return;
    }
    BOOL sheets = [[NSUserDefaults standardUserDefaults] boolForKey:AW_KEY_PAGE_EDGES];
    NSRect bounds = [[splitView superview] bounds];
    float left = [AWFrameView leftMargin];
    NSRect inner = NSMakeRect(left, AW_STATUS_HEIGHT,
                              bounds.size.width - left - [AWFrameView rightMarginWithSheets:sheets],
                              bounds.size.height - AW_STATUS_HEIGHT - 1.0f);   // 上の 1 ポイントは境目の線
    if (!NSEqualRects(inner, [splitView frame])) {
        layingOut = YES;   // 欄の幅が変わっても、使う人が決めた幅として覚えない
        [splitView setFrame:inner];
        layingOut = NO;
        [self layoutPanes];
    }
    [frameView setPaperRect:inner showsSheets:sheets];
}

// 新しい macOS：タイトルバーを枠と同じ色にする。夜はウインドウ全体を暗い地用の見た目にする
// （題名や下の欄のボタンの字が読めるように）。使う命令は 10.10 以降のものなので、あるか確かめて名前で呼ぶ
- (void)applyFrameAppearance
{
    if (frameView == nil) {
        return;
    }
    NSWindow *window = [self window];
    if ([window respondsToSelector:@selector(setTitlebarAppearsTransparent:)]) {
        [window setValue:[NSNumber numberWithBool:YES] forKey:@"titlebarAppearsTransparent"];
    }
    [window setBackgroundColor:[AWDocument frameColor]];
    Class appearanceClass = NSClassFromString(@"NSAppearance");
    if (appearanceClass != nil && [window respondsToSelector:@selector(setAppearance:)]) {
        id appearance = nil;   // nil ならいつもの明るい見た目
        id buttonAppearance = nil;   // nil ならウインドウと同じ
        if ([AWDocument isNightPaper]) {
            appearance = [appearanceClass performSelector:@selector(appearanceNamed:)
                                               withObject:@"NSAppearanceNameDarkAqua"];   // 10.14 以降
            if (appearance == nil) {
                appearance = [appearanceClass performSelector:@selector(appearanceNamed:)
                                                   withObject:@"NSAppearanceNameVibrantDark"];
                // 10.13 までの暗い見た目では、押し込んだボタンが薄紫の地に白い字になって読めない
                // （2026-12-19、High Sierra で確かめた）。下の欄のボタンだけ、いつもの青と白のボタンにする
                buttonAppearance = [appearanceClass performSelector:@selector(appearanceNamed:)
                                                         withObject:@"NSAppearanceNameAqua"];
            }
        }
        [window performSelector:@selector(setAppearance:) withObject:appearance];
        [outlineToggle performSelector:@selector(setAppearance:) withObject:buttonAppearance];
        [cardToggle performSelector:@selector(setAppearance:) withObject:buttonAppearance];
        [modeControl performSelector:@selector(setAppearance:) withObject:buttonAppearance];
    }
    [statusField setTextColor:[AWDocument frameTextColor]];
    [frameView setNeedsDisplay:YES];
}

// 表示する欄を NSSplitView に並べ、それぞれの幅を決める
- (void)layoutPanes
{
    if (focusWindow != nil) {
        return;   // 集中モードの間は、本文欄が別のウインドウに移っているので並べ直さない
    }
    layingOut = YES;

    // 日記ではカード欄を出さない（書くときに余計なものが目に入らないように）
    BOOL showCards = cardVisible && !diaryMode;
    NSMutableArray *wanted = [NSMutableArray array];
    if (outlineVisible) {
        [wanted addObject:outlinePane];
    }
    if (showCards) {
        [wanted addObject:cardPane];
    }
    // 縦書きで読んでいる間は、本文欄の場所に縦書きの画面を入れる（本文欄は retain してあるので外しても消えない）
    NSView *mainPane = (readingView != nil) ? (NSView *)readingView : textPane;
    [wanted addObject:mainPane];

    // 並びが変わったときだけ、欄を外して付け直す
    if (![[splitView subviews] isEqualToArray:wanted]) {
        NSResponder *first = [[self window] firstResponder];
        NSArray *current = [[[splitView subviews] copy] autorelease];
        unsigned int i;
        for (i = 0; i < [current count]; i++) {
            [[current objectAtIndex:i] removeFromSuperview];
        }
        for (i = 0; i < [wanted count]; i++) {
            [splitView addSubview:[wanted objectAtIndex:i]];
        }
        // 外したときに入力先が外れたら、本文欄に戻す
        if ([first isKindOfClass:[NSView class]] && [(NSView *)first window] == nil) {
            [[self window] makeFirstResponder:(readingView != nil) ? (NSView *)readingView : textView];
        }
    }

    // 幅を決める。本文欄は AW_TEXT_MIN_WIDTH 以上を残す
    NSRect bounds = [splitView bounds];
    float divider = [splitView dividerThickness];
    int sideCount = (int)[wanted count] - 1;
    float available = bounds.size.width - AW_TEXT_MIN_WIDTH - divider * sideCount;
    float limit = (sideCount > 0) ? MAX(AW_PANE_MIN_WIDTH, available / sideCount) : 0;
    float x = 0;

    if (outlineVisible) {
        float w = MAX(AW_PANE_MIN_WIDTH, MIN(outlineWidth, limit));
        [outlinePane setFrame:NSMakeRect(x, 0, w, bounds.size.height)];
        x += w + divider;
    }
    if (showCards) {
        float w = MAX(AW_PANE_MIN_WIDTH, MIN(cardWidth, limit));
        [cardPane setFrame:NSMakeRect(x, 0, w, bounds.size.height)];
        x += w + divider;
    }
    [mainPane setFrame:NSMakeRect(x, 0, MAX(0, bounds.size.width - x), bounds.size.height)];

    // 一覧の列を欄の幅にそろえる（開いた直後は列が欄より広く、長い名前の「…」が見えなかった。2026-12-20）
    [(NSTableView *)[(NSScrollView *)headingList documentView] sizeLastColumnToFit];
    [(NSTableView *)[(NSScrollView *)fileList documentView] sizeLastColumnToFit];

    [splitView setNeedsDisplay:YES];

    // 下の欄のボタンの「へこみ」を、欄が出ているかどうかにそろえる
    [outlineToggle setState:outlineVisible ? NSOnState : NSOffState];
    [cardToggle setState:cardVisible ? NSOnState : NSOffState];
    [cardToggle setHidden:diaryMode];
    [self applyLeftMode];   // 日記の一覧は日付なので、見出しは足さない・原稿一覧も出さない
    layingOut = NO;
}

- (void)saveLayoutDefaults
{
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud setBool:outlineVisible forKey:AW_KEY_OUTLINE_VISIBLE];
    [ud setBool:cardVisible forKey:AW_KEY_CARD_VISIBLE];
    [ud setFloat:outlineWidth forKey:AW_KEY_OUTLINE_WIDTH];
    [ud setFloat:cardWidth forKey:AW_KEY_CARD_WIDTH];
}

// 欄を出し入れすると本文の幅が変わって行の折り返しが変わるので、
// 全部見えている最初の行が、切り替えたあともいちばん上に来るようにする（読んでいる場所がずれないように）
- (IBAction)toggleOutlinePane:(id)sender
{
    unsigned int top = [self firstVisibleCharacter];
    outlineVisible = !outlineVisible;
    if (outlineVisible && leftMode == 1) {
        [self refreshFileList];
    }
    [self layoutPanes];
    [self scrollCharacterToTop:top];
    [self saveLayoutDefaults];
}

// ⌘⌥1：見出し一覧を出す。もう出ていれば左の欄を隠す
- (IBAction)showHeadingList:(id)sender
{
    if (outlineVisible && (leftMode == 0 || diaryMode)) {
        [self toggleOutlinePane:sender];
        return;
    }
    [self setLeftMode:0];
    if (!outlineVisible) {
        [self toggleOutlinePane:sender];
    }
}

// ⌘⌥3：原稿一覧を出す。もう出ていれば左の欄を隠す
- (IBAction)showFileList:(id)sender
{
    if (diaryMode) {
        return;
    }
    if (outlineVisible && leftMode == 1) {
        [self toggleOutlinePane:sender];
        return;
    }
    [self setLeftMode:1];
    if (!outlineVisible) {
        [self toggleOutlinePane:sender];
    }
    [[self window] makeFirstResponder:[(NSScrollView *)fileList documentView]];   // すぐ ↑↓ と Return で選べるように
}

- (IBAction)toggleCardPane:(id)sender
{
    unsigned int top = [self firstVisibleCharacter];
    cardVisible = !cardVisible;
    [self layoutPanes];
    [self scrollCharacterToTop:top];
    [self saveLayoutDefaults];
}

// 本文で、全部見えている最初の行の頭の字の位置
- (unsigned int)firstVisibleCharacter
{
    NSLayoutManager *layoutManager = [textView layoutManager];
    NSRect visible = [textView visibleRect];
    NSPoint origin = [textView textContainerOrigin];
    visible.origin.x -= origin.x;
    visible.origin.y -= origin.y;
    // まだ並べていない部分を、ここで並べさせない（重くしないため）
    NSRange glyphs = [layoutManager glyphRangeForBoundingRectWithoutAdditionalLayout:visible
                                                                     inTextContainer:[textView textContainer]];
    if (glyphs.length == 0) {
        return [layoutManager characterIndexForGlyphAtIndex:glyphs.location];
    }
    // いちばん上の行が半分隠れているときは、その次の行（全部見えている最初の行）を基準にする
    NSRange lineGlyphs;
    NSRect lineRect = [layoutManager lineFragmentRectForGlyphAtIndex:glyphs.location effectiveRange:&lineGlyphs];
    unsigned int glyph;
    if (lineRect.origin.y < visible.origin.y - 0.5 && NSMaxRange(lineGlyphs) < NSMaxRange(glyphs)) {
        glyph = NSMaxRange(lineGlyphs);
    } else {
        glyph = lineGlyphs.location;
    }
    return [layoutManager characterIndexForGlyphAtIndex:glyph];
}

// location の字の行が、本文のいちばん上に来るようにスクロールする（カーソルは動かさない）
- (void)scrollCharacterToTop:(unsigned int)location
{
    NSLayoutManager *layoutManager = [textView layoutManager];
    if ([layoutManager numberOfGlyphs] == 0 || location == 0) {
        [self scrollLineOffsetToTop:0];
        return;
    }
    // 縦書きでは 2 回（理由は jumpToRange:lineAtTop: と同じ）
    int pass, passes = [self writesVertically] ? 2 : 1;
    for (pass = 0; pass < passes; pass++) {
        [self scrollLineOffsetToTop:[self lineOffsetOfCharacter:location]];
    }
}

// location の字のある行の位置（本文欄の中の座標で、行の並ぶ向きの位置）
- (float)lineOffsetOfCharacter:(unsigned int)location
{
    NSLayoutManager *layoutManager = [textView layoutManager];
    unsigned int glyphCount = [layoutManager numberOfGlyphs];
    if (glyphCount == 0) {
        return 0;
    }
    // glyphIndexForCharacterAtIndex: は 10.5 からなので、Tiger にもある glyphRangeForCharacterRange: を使う
    NSRange glyphs = [layoutManager glyphRangeForCharacterRange:NSMakeRange(location, 0) actualCharacterRange:NULL];
    unsigned int glyph = MIN(glyphs.location, glyphCount - 1);
    NSRect lineRect = [layoutManager lineFragmentRectForGlyphAtIndex:glyph effectiveRange:NULL];
    return lineRect.origin.y + [textView textContainerOrigin].y;
}

// 行の位置 y（本文欄の中の座標）が、本文欄の頭（横書きは上、縦書きは右）に来るようにスクロールする
- (void)scrollLineOffsetToTop:(float)y
{
    NSScrollView *scrollView = [textView enclosingScrollView];
    NSClipView *clip = [scrollView contentView];
    if ([self writesVertically]) {
        // 縦書きのあいだは本文欄の中の座標が 90 度回っていて、y は右の端から左へ進む。
        // 枠（clip）の左の端の位置は「全体の幅 − y − 見えている幅」になる。
        // （scrollPoint: に任せると、縦書きでは 1〜2 行ずれた所に止まった。2026-12-17 に確かめた）
        float total = NSWidth([textView frame]);
        float visibleWidth = NSWidth([clip bounds]);
        float x = total - y - visibleWidth;
        x = floor(MIN(MAX(0, total - visibleWidth), MAX(0, x)));
        [clip scrollToPoint:NSMakePoint(x, [clip bounds].origin.y)];
        [scrollView reflectScrolledClipView:clip];
        return;
    }
    float visibleHeight = [clip bounds].size.height;
    float maxY = MAX(0, [textView frame].size.height - visibleHeight);
    [clip scrollToPoint:NSMakePoint(0, MIN(maxY, MAX(0, y)))];
    [scrollView reflectScrolledClipView:clip];
}

// メニューの文字を「表示」「隠す」に切り替える
- (BOOL)validateMenuItem:(NSMenuItem *)item
{
    SEL action = [item action];
    if (action == @selector(toggleFocusMode:)) {
        [item setTitle:(focusWindow != nil) ? AWStr("集中モードを終える") : AWStr("集中モード")];
        return readingView == nil;   // 縦書きで読んでいる間は使わない
    }
    if (action == @selector(toggleSpellChecking:)) {
        [item setState:[AWDocument spellCheckEnabled] ? NSOnState : NSOffState];
        return YES;
    }
    if (action == @selector(toggleVerticalReading:)) {
        [item setTitle:(readingView != nil) ? AWStr("横書きに戻る") : AWStr("縦書きで読む")];
        return focusWindow == nil;   // 集中モードの間は使わない
    }
    if (readingView != nil && (action == @selector(setHeadingLevel:) || action == @selector(insertToday:))) {
        return NO;   // 縦書きで読んでいる間は、本文を書き換える操作はしない
    }
    if (focusWindow != nil && (action == @selector(toggleOutlinePane:) || action == @selector(toggleCardPane:)
                               || action == @selector(setGoal:) || action == @selector(showHeadingList:)
                               || action == @selector(showFileList:))) {
        return NO;   // 集中モードの間は使わない
    }
    if (action == @selector(toggleOutlinePane:)) {
        [item setTitle:outlineVisible ? AWStr("見出し一覧を隠す") : AWStr("見出し一覧を表示")];
        return YES;
    }
    if (action == @selector(showHeadingList:)) {
        BOOL shown = outlineVisible && (leftMode == 0 || diaryMode);
        [item setTitle:shown ? AWStr("見出し一覧を隠す") : AWStr("見出し一覧を表示")];
        return YES;
    }
    if (action == @selector(showFileList:)) {
        [item setTitle:(outlineVisible && leftMode == 1 && !diaryMode) ? AWStr("原稿一覧を隠す")
                                                                       : AWStr("原稿一覧を表示")];
        return !diaryMode;   // 日記は日付の一覧を使う
    }
    if (action == @selector(setFocusMode:)) {
        int current = [[NSUserDefaults standardUserDefaults] integerForKey:AW_KEY_FOCUS_MODE];
        [item setState:([item tag] == current) ? NSOnState : NSOffState];
        return readingView == nil;
    }
    if (action == @selector(toggleTypewriter:)) {
        [item setState:[[NSUserDefaults standardUserDefaults] boolForKey:AW_KEY_TYPEWRITER] ? NSOnState : NSOffState];
        return readingView == nil && ![self writesVertically];   // 縦書きで書いている間は使わない
    }
    if (action == @selector(setVerticalChars:)) {
        int current = [[NSUserDefaults standardUserDefaults] integerForKey:AW_KEY_VERTICAL_CHARS];
        [item setState:([item tag] == current) ? NSOnState : NSOffState];
        return [AWTextView canWriteVertically];
    }
    if (action == @selector(toggleVerticalLayout:)) {
        [item setState:[self writesVertically] ? NSOnState : NSOffState];
        return readingView == nil && [AWTextView canWriteVertically];   // Tiger〜10.6 では選べない
    }
    if (action == @selector(newManuscript:)) {
        return !diaryMode && newFilePanel == nil && quickOpen == nil;
    }
    if (action == @selector(openQuickly:)) {
        return readingView == nil && newFilePanel == nil && quickOpen == nil;
    }
    if (action == @selector(toggleCardPane:)) {
        [item setTitle:cardVisible ? AWStr("カード欄を隠す") : AWStr("カード欄を表示")];
        return !diaryMode;   // 日記ではカード欄を使わない
    }
    if (action == @selector(insertToday:)) {
        return diaryMode;   // 日記のときだけ使える
    }
    if (action == @selector(setGoal:)) {
        return !diaryMode;  // 日記では目標字数を使わない
    }
    return YES;   // NSWindowController にはこのメソッドが無いので super は呼ばない
}

#pragma mark 見出しをつける（書式メニューと「追加＋」）

// 行の先頭にある見出しの記号（#・■・□）と、そのあとの空白の文字数を返す
static unsigned int AWHeadingMarkLength(NSString *line)
{
    unsigned int length = [line length];
    unsigned int i = 0;
    if (length == 0) {
        return 0;
    }
    unichar c = [line characterAtIndex:0];
    if (c == '#') {
        while (i < length && [line characterAtIndex:i] == '#') {
            i++;
        }
    } else if (c == 0x25A0 || c == 0x25A1) {   // ■ □
        i = 1;
    } else {
        return 0;
    }
    while (i < length) {
        c = [line characterAtIndex:i];
        if (c != ' ' && c != '\t' && c != 0x3000) {   // 半角・タブ・全角の空白を飛ばす
            break;
        }
        i++;
    }
    return i;
}

// 階層の数だけ # を並べ、空白を 1 つ足す（例：2 → "## "）
static NSString *AWHeadingMark(int level)
{
    NSMutableString *mark = [NSMutableString string];
    int i;
    for (i = 0; i < level; i++) {
        [mark appendString:@"#"];
    }
    [mark appendString:@" "];
    return mark;
}

// 本文の一部を書き換える。⌘Z で取り消せるように、NSTextView の決まった手順で行う
- (void)replaceTextInRange:(NSRange)range withString:(NSString *)string
{
    if (![textView shouldChangeTextInRange:range replacementString:string]) {
        return;
    }
    NSAttributedString *attributed = [[NSAttributedString alloc] initWithString:string
                                                                     attributes:[AWDocument defaultTextAttributes]];
    [[textView textStorage] replaceCharactersInRange:range withAttributedString:attributed];
    [attributed release];
    [textView didChangeText];
}

- (IBAction)setHeadingLevel:(id)sender
{
    int level = [sender tag];
    NSString *text = [[textView textStorage] string];
    NSRange selection = [textView selectedRange];
    NSUInteger lineStart, lineEnd, contentsEnd;
    [text getLineStart:&lineStart end:&lineEnd contentsEnd:&contentsEnd forRange:NSMakeRange(selection.location, 0)];

    NSString *line = [text substringWithRange:NSMakeRange(lineStart, contentsEnd - lineStart)];
    unsigned int markLength = AWHeadingMarkLength(line);
    NSString *name = [line substringFromIndex:markLength];

    if (level <= 0) {
        // 見出しをやめる：記号だけを消す
        if (markLength == 0) {
            NSBeep();   // もともと見出しではない
            return;
        }
        [self replaceTextInRange:NSMakeRange(lineStart, markLength) withString:@""];
        [textView setSelectedRange:NSMakeRange(lineStart + [name length], 0)];
    } else if ([name length] == 0) {
        // 空の行なら「新しい見出し」と入れて、その文字を選ぶ（そのまま打てば名前になる）
        NSString *mark = AWHeadingMark(level);
        NSString *newName = AWStr("新しい見出し");
        [self replaceTextInRange:NSMakeRange(lineStart, contentsEnd - lineStart)
                      withString:[mark stringByAppendingString:newName]];
        [textView setSelectedRange:NSMakeRange(lineStart + [mark length], [newName length])];
    } else {
        // 文字のある行：先頭の記号だけを付け替える。カーソルは同じ文字の位置に残す
        NSString *mark = AWHeadingMark(level);
        [self replaceTextInRange:NSMakeRange(lineStart, markLength) withString:mark];
        unsigned int nameStart = lineStart + [mark length];
        unsigned int cursor = nameStart;
        if (selection.location > lineStart + markLength) {
            cursor = nameStart + (selection.location - lineStart - markLength);
        }
        [textView setSelectedRange:NSMakeRange(cursor, 0)];
    }

    [[self window] makeFirstResponder:textView];
    [textView scrollRangeToVisible:[textView selectedRange]];
    [self updateHeadings];   // 0.5 秒待たずに、すぐ一覧へ出す
}

// 見出し一覧の「追加＋」：どの大きさの見出しを足すかを選ぶメニューを出す
- (void)showAddHeadingMenu:(id)sender
{
    NSMenu *menu = [[[NSMenu alloc] initWithTitle:@""] autorelease];
    NSMenuItem *item;
    item = [menu addItemWithTitle:AWStr("大見出しを追加") action:@selector(addHeading:) keyEquivalent:@""];
    [item setTag:1];
    [item setTarget:self];
    item = [menu addItemWithTitle:AWStr("中見出しを追加") action:@selector(addHeading:) keyEquivalent:@""];
    [item setTag:2];
    [item setTarget:self];
    item = [menu addItemWithTitle:AWStr("小見出しを追加") action:@selector(addHeading:) keyEquivalent:@""];
    [item setTag:3];
    [item setTarget:self];
    [NSMenu popUpContextMenu:menu withEvent:[NSApp currentEvent] forView:sender];
}

// カーソルのある行が空ならそこを、文字があればその行の下に新しい行を作って見出しにする
- (void)addHeading:(id)sender
{
    [self exitVerticalReading];   // 本文を書き換えるので、縦書きで読んでいたら横書きに戻ってから足す
    NSString *text = [[textView textStorage] string];
    NSRange selection = [textView selectedRange];
    NSUInteger lineStart, lineEnd, contentsEnd;
    [text getLineStart:&lineStart end:&lineEnd contentsEnd:&contentsEnd forRange:NSMakeRange(selection.location, 0)];

    if (contentsEnd > lineStart) {
        // 行の終わりで改行して、空の行を作る
        [self replaceTextInRange:NSMakeRange(contentsEnd, 0) withString:@"\n"];
        [textView setSelectedRange:NSMakeRange(contentsEnd + 1, 0)];
    }
    [self setHeadingLevel:sender];   // 空の行なので「新しい見出し」が入って選ばれる
}

#pragma mark 見出し行の太字

// 環境設定のフォントと、その太字版を用意する（フォントが変わったときだけ作り直す）
- (void)updateHeadingFonts
{
    NSFont *font = [[AWDocument defaultTextAttributes] objectForKey:NSFontAttributeName];
    if (font == nil || [font isEqual:regularFont]) {
        return;
    }
    [regularFont release];
    regularFont = [font retain];
    [boldFont release];
    // 同じ書体の太い版（ヒラギノ明朝 W3 なら W6）。無ければ元のまま
    boldFont = [[[NSFontManager sharedFontManager] convertFont:font toHaveTrait:NSBoldFontMask] retain];
}

// range を含む行を調べ、見出し行は太字、それ以外は普通の文字にする
- (void)applyHeadingStyleInRange:(NSRange)range
{
    NSTextStorage *storage = [textView textStorage];
    NSString *text = [storage string];
    unsigned int length = [text length];
    if (length == 0) {
        return;
    }
    [self updateHeadingFonts];
    if (regularFont == nil || boldFont == nil) {
        return;
    }

    range = [text lineRangeForRange:NSMakeRange(MIN(range.location, length),
                                                MIN(range.length, length - MIN(range.location, length)))];
    NSUInteger lineEnd = range.location;
    unsigned int end = NSMaxRange(range);
    while (lineEnd < end) {
        NSUInteger lineStart, contentsEnd;
        [text getLineStart:&lineStart end:&lineEnd contentsEnd:&contentsEnd forRange:NSMakeRange(lineEnd, 0)];
        if (contentsEnd <= lineStart) {
            continue;   // 空行
        }
        int level = [AWOutlineParser headingLevelInString:text lineStart:lineStart
                                              contentsEnd:contentsEnd titleStart:NULL];
        NSFont *wanted = (level > 0) ? boldFont : regularFont;
        // 行全体が同じフォントならそのまま（無駄な書き換えをしない）
        NSRange same;
        NSFont *current = [storage attribute:NSFontAttributeName atIndex:lineStart
                       longestEffectiveRange:&same inRange:NSMakeRange(lineStart, contentsEnd - lineStart)];
        if (current == wanted && NSMaxRange(same) >= contentsEnd) {
            continue;
        }
        [storage addAttribute:NSFontAttributeName value:wanted
                        range:NSMakeRange(lineStart, contentsEnd - lineStart)];
    }
}

// 本文が書き換わる直前に呼ばれる（NSTextStorage の delegate）。変わった行の太字を直す
- (void)textStorageWillProcessEditing:(NSNotification *)notification
{
    NSTextStorage *storage = [notification object];
    [self applyHeadingStyleInRange:[storage editedRange]];
}

#pragma mark 見出しの短い名前（見出し一覧のダブルクリック）

// 一覧で名前が書き換えられた。一覧に出す名前だけを変え、本文は変えない（2026-12-20。0.7 までは本文も変えていた）
- (void)outlineController:(AWOutlineController *)controller
            renameHeading:(AWHeading *)heading
                       to:(NSString *)newTitle
{
    NSString *name = [newTitle stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([name length] == 0 || [name isEqualToString:[heading title]]) {
        name = nil;   // 空にした・本文の見出しと同じなら、短い名前を外す
    }
    if ([[heading title] length] == 0 && [name isEqualToString:AWStr("（無題）")]) {
        name = nil;   // 文字の無い見出しの「（無題）」をそのまま確定しただけ
    }
    [self setShortName:name ofHeading:heading];
}

- (void)setShortName:(NSString *)name ofHeading:(AWHeading *)heading
{
    NSString *old = [heading shortName];
    if (old == name || [old isEqualToString:name]) {
        return;
    }
    // ⌘Z で前の名前に戻せるようにする（見出しは作り直されることがあるので、経路と番号で覚える）
    NSUndoManager *undo = [[self document] undoManager];
    NSMutableDictionary *back = [NSMutableDictionary dictionaryWithObjectsAndKeys:
                                    [heading path], @"path",
                                    [NSNumber numberWithInt:[heading pathIndex]], @"index", nil];
    if (old != nil) {
        [back setObject:old forKey:@"name"];
    }
    [undo registerUndoWithTarget:self selector:@selector(undoShortName:) object:back];
    [undo setActionName:AWStr("見出しの名前の変更")];

    [outlineController setShortName:name ofHeading:heading];
    AWDocument *document = [self document];
    [[document cardStore] setHeadingNames:[outlineController headingNameEntries]];
    [document cardsDidChange];        // .cards にすぐ保存する（まだ保存していない原稿は、保存するときに）
    [cardController refreshLinks];    // カードの結びつき先の名前も変える
}

- (void)undoShortName:(NSDictionary *)back
{
    [self flushHeadings];
    NSArray *headings = [outlineController headings];
    int index = [AWCardLinker indexOfHeadingWithPath:[back objectForKey:@"path"]
                                               index:[[back objectForKey:@"index"] intValue] inHeadings:headings];
    if (index >= 0) {
        [self setShortName:[back objectForKey:@"name"] ofHeading:[headings objectAtIndex:index]];
    }
}

// 本文が変わってから一覧の更新を待っている間なら、待たずに更新する
- (void)flushHeadings
{
    if (outlineTimer != nil) {
        NSTimer *timer = [[outlineTimer retain] autorelease];   // 動かしている途中で消えないように
        [timer fire];   // 1 回だけのタイマーなので、これで終わる
    }
}

// 短い名前を付けた見出し行の位置（「見出しも書き出す」を外しても、本文として書き出す行）
- (NSIndexSet *)namedHeadingLocations
{
    [self flushHeadings];
    NSMutableIndexSet *set = [NSMutableIndexSet indexSet];
    NSArray *headings = [outlineController headings];
    unsigned int i;
    for (i = 0; i < [headings count]; i++) {
        AWHeading *heading = [headings objectAtIndex:i];   // 型をはっきり書く
        if ([heading shortName] != nil && [[heading title] length] > 0) {   // 「■」だけの行は、残しても空の段落になるだけ
            [set addIndex:[heading location]];
        }
    }
    return set;
}


#pragma mark 書き出し（Word）

#define AW_KEY_EXPORT_LAYOUT    @"AWExportLayout"
#define AW_KEY_EXPORT_FONT      @"AWExportFont"
#define AW_KEY_EXPORT_HEADINGS  @"AWExportHeadings"
#define AW_KEY_EXPORT_BREAK     @"AWExportChapterBreak"
#define AW_KEY_EXPORT_FULLWIDTH @"AWExportFullWidth"
#define AW_KEY_EXPORT_RUBY      @"AWExportRuby"

- (IBAction)exportWord:(id)sender
{
    exportFormat = 0;
    [self showExportPanel];
}

- (IBAction)exportRTF:(id)sender
{
    exportFormat = 1;
    [self showExportPanel];
}

- (IBAction)exportGenkoPDF:(id)sender
{
    exportFormat = 2;
    [self showExportPanel];
}

// カーソルのある章（大見出しから次の大見出しの手前まで）を原稿用紙の PDF にして、プレビュー.app で開く
- (IBAction)previewGenko:(id)sender
{
    NSString *text = [[textView textStorage] string];
    unsigned int cursor = [textView selectedRange].location;
    NSArray *headings = [outlineController headings];
    unsigned int start = 0, end = [text length];
    unsigned int i;
    for (i = 0; i < [headings count]; i++) {
        AWHeading *heading = [headings objectAtIndex:i];   // 型をはっきり書く
        if ([heading level] != 1) {
            continue;
        }
        if ([heading location] <= cursor) {
            start = [heading location];   // カーソルより前の、いちばん近い大見出し
        } else {
            end = [heading location];     // カーソルより後の、最初の大見出し
            break;
        }
    }
    if (start > end || end > [text length]) {
        start = 0;
        end = [text length];
    }
    NSString *chapter = [text substringWithRange:NSMakeRange(start, end - start)];
    NSString *title = [[[self document] displayName] stringByDeletingPathExtension];
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:
                         [NSString stringWithFormat:AWStr("%@（原稿用紙プレビュー）.pdf"), title]];
    NSString *message = nil;
    if (![AWGenkoView exportText:chapter title:title toPath:path
                 includeHeadings:YES keepHeadings:nil chapterBreak:NO ruby:YES pages:NULL error:&message]) {
        NSBeginAlertSheet(AWStr("プレビューを作れませんでした"), @"OK", nil, nil, [self window],
                          nil, NULL, NULL, NULL, @"%@", (message != nil) ? message : @"");
        return;
    }
    [[NSWorkspace sharedWorkspace] openFile:path withApplication:@"Preview"];
}

// 書き出しの画面（Word と RTF で同じ選択肢）
- (void)showExportPanel
{
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    // 初めての書き出しの体裁：日本語なら A4 縦書き、英語なら A4 横書き（全角にもしない）
    BOOL japanese = AWIsJapanese();
    NSDictionary *initial = [NSDictionary dictionaryWithObjectsAndKeys:
                                [NSNumber numberWithInt:japanese ? 0 : 2], AW_KEY_EXPORT_LAYOUT,
                                [NSNumber numberWithInt:0], AW_KEY_EXPORT_FONT,
                                [NSNumber numberWithBool:YES], AW_KEY_EXPORT_HEADINGS,
                                [NSNumber numberWithBool:NO], AW_KEY_EXPORT_BREAK,
                                [NSNumber numberWithBool:japanese], AW_KEY_EXPORT_FULLWIDTH,
                                [NSNumber numberWithBool:YES], AW_KEY_EXPORT_RUBY, nil];
    [ud registerDefaults:initial];

    // 保存の画面の下に足す選択肢
    NSView *options = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 440, 170)] autorelease];
    NSArray *labels = [NSArray arrayWithObjects:AWStr("体裁："), AWStr("フォント："), nil];
    unsigned int n;
    for (n = 0; n < [labels count]; n++) {
        NSTextField *label = [[[NSTextField alloc] initWithFrame:NSMakeRect(0, 140 - 30 * n, 70, 17)] autorelease];
        [label setEditable:NO];
        [label setBordered:NO];
        [label setDrawsBackground:NO];
        [label setAlignment:NSRightTextAlignment];
        [label setStringValue:[labels objectAtIndex:n]];
        [options addSubview:label];
    }

    exportLayoutPopup = [[[NSPopUpButton alloc] initWithFrame:NSMakeRect(72, 134, 280, 26) pullsDown:NO] autorelease];
    [exportLayoutPopup addItemsWithTitles:[AWDocxExporter layoutNames]];
    [exportLayoutPopup selectItemAtIndex:[ud integerForKey:AW_KEY_EXPORT_LAYOUT]];
    [options addSubview:exportLayoutPopup];

    exportFontPopup = [[[NSPopUpButton alloc] initWithFrame:NSMakeRect(72, 104, 280, 26) pullsDown:NO] autorelease];
    [exportFontPopup addItemsWithTitles:[AWDocxExporter fontNames]];
    [exportFontPopup selectItemAtIndex:[ud integerForKey:AW_KEY_EXPORT_FONT]];
    [options addSubview:exportFontPopup];

    exportHeadingsCheck = [[[NSButton alloc] initWithFrame:NSMakeRect(72, 80, 360, 20)] autorelease];
    [exportHeadingsCheck setButtonType:NSSwitchButton];
    [exportHeadingsCheck setTitle:AWStr("見出しも書き出す（外すと、見出しは目印として使うだけ）")];
    [exportHeadingsCheck setState:[ud boolForKey:AW_KEY_EXPORT_HEADINGS] ? NSOnState : NSOffState];
    [options addSubview:exportHeadingsCheck];

    exportBreakCheck = [[[NSButton alloc] initWithFrame:NSMakeRect(72, 56, 360, 20)] autorelease];
    [exportBreakCheck setButtonType:NSSwitchButton];
    [exportBreakCheck setTitle:AWStr("大見出し（章）の前で改ページする")];
    [exportBreakCheck setState:[ud boolForKey:AW_KEY_EXPORT_BREAK] ? NSOnState : NSOffState];
    [options addSubview:exportBreakCheck];

    exportFullWidthCheck = [[[NSButton alloc] initWithFrame:NSMakeRect(72, 32, 360, 20)] autorelease];
    [exportFullWidthCheck setButtonType:NSSwitchButton];
    [exportFullWidthCheck setTitle:AWStr("半角の英数字を全角にする（縦書きで横に寝ないように）")];
    [exportFullWidthCheck setState:[ud boolForKey:AW_KEY_EXPORT_FULLWIDTH] ? NSOnState : NSOffState];
    [options addSubview:exportFullWidthCheck];

    exportRubyCheck = [[[NSButton alloc] initWithFrame:NSMakeRect(72, 8, 360, 20)] autorelease];
    [exportRubyCheck setButtonType:NSSwitchButton];
    [exportRubyCheck setTitle:AWStr("《》のルビをふりがなにする（漢字《かんじ》｜親文字《おやもじ》）")];
    [exportRubyCheck setState:[ud boolForKey:AW_KEY_EXPORT_RUBY] ? NSOnState : NSOffState];
    [options addSubview:exportRubyCheck];

    NSSavePanel *panel = [NSSavePanel savePanel];
    NSString *extension = (exportFormat == 2) ? @"pdf" : (exportFormat == 1) ? @"rtf" : @"docx";
    [panel setTitle:(exportFormat == 2) ? AWStr("原稿用紙（PDF）で書き出す")
                   : (exportFormat == 1) ? AWStr("RTF 形式で書き出す") : AWStr("Word 形式で書き出す")];
    if (exportFormat == 2) {
        // 原稿用紙は体裁（A4 横・20×20）・フォント（ヒラギノ明朝）・全角が決まっているので選べない
        [exportLayoutPopup setEnabled:NO];
        [exportFontPopup setEnabled:NO];
        [exportFullWidthCheck setEnabled:NO];
    }
    [panel setRequiredFileType:extension];
    [panel setCanSelectHiddenExtension:YES];
    [panel setAccessoryView:options];

    // 名前は原稿の名前（.txt を取ったもの）、置き場所は原稿と同じフォルダ
    NSString *path = [[[self document] fileURL] path];
    NSString *name = [[[self document] displayName] stringByDeletingPathExtension];
    NSString *folder = (path != nil) ? [path stringByDeletingLastPathComponent] : nil;
    [panel beginSheetForDirectory:folder
                             file:[name stringByAppendingPathExtension:extension]
                   modalForWindow:[self window]
                    modalDelegate:self
                   didEndSelector:@selector(exportPanelDidEnd:returnCode:contextInfo:)
                      contextInfo:NULL];
}

- (void)exportPanelDidEnd:(NSSavePanel *)panel returnCode:(int)returnCode contextInfo:(void *)contextInfo
{
    int layout = [exportLayoutPopup indexOfSelectedItem];
    int font = [exportFontPopup indexOfSelectedItem];
    BOOL headings = ([exportHeadingsCheck state] == NSOnState);
    BOOL chapterBreak = ([exportBreakCheck state] == NSOnState);
    BOOL fullWidth = ([exportFullWidthCheck state] == NSOnState);
    BOOL ruby = ([exportRubyCheck state] == NSOnState);
    exportLayoutPopup = nil;
    exportFontPopup = nil;
    exportHeadingsCheck = nil;
    exportBreakCheck = nil;
    exportFullWidthCheck = nil;
    exportRubyCheck = nil;
    if (returnCode != NSOKButton) {
        return;
    }
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud setInteger:layout forKey:AW_KEY_EXPORT_LAYOUT];
    [ud setInteger:font forKey:AW_KEY_EXPORT_FONT];
    [ud setBool:headings forKey:AW_KEY_EXPORT_HEADINGS];
    [ud setBool:chapterBreak forKey:AW_KEY_EXPORT_BREAK];
    [ud setBool:fullWidth forKey:AW_KEY_EXPORT_FULLWIDTH];
    [ud setBool:ruby forKey:AW_KEY_EXPORT_RUBY];

    [panel orderOut:nil];   // 保存の画面を先に閉じる（NSSavePanel はそれ自体がウインドウ）
    NSString *path = [panel filename];
    NSString *message = nil;
    NSString *title = [[[self document] displayName] stringByDeletingPathExtension];
    NSIndexSet *named = [self namedHeadingLocations];
    BOOL ok;
    if (exportFormat == 2) {
        ok = [AWGenkoView exportText:[[textView textStorage] string]
                               title:title
                              toPath:path
                     includeHeadings:headings
                        keepHeadings:named
                        chapterBreak:chapterBreak
                                ruby:ruby
                               pages:NULL
                               error:&message];
    } else if (exportFormat == 1) {
        ok = [AWRtfExporter exportText:[[textView textStorage] string]
                                toPath:path
                                layout:(AWExportLayout)layout
                                  font:(AWExportFont)font
                       includeHeadings:headings
                          keepHeadings:named
                          chapterBreak:chapterBreak
                             fullWidth:fullWidth
                                  ruby:ruby
                                 error:&message];
    } else {
        ok = [AWDocxExporter exportText:[[textView textStorage] string]
                                  title:title
                                 toPath:path
                                 layout:(AWExportLayout)layout
                                   font:(AWExportFont)font
                        includeHeadings:headings
                           keepHeadings:named
                           chapterBreak:chapterBreak
                              fullWidth:fullWidth
                                   ruby:ruby
                                  error:&message];
    }
    if (!ok) {
        NSBeginAlertSheet(AWStr("書き出せませんでした"), @"OK", nil, nil, [self window],
                          nil, NULL, NULL, NULL, @"%@", (message != nil) ? message : @"");
        return;
    }
    // できあがったファイルを Finder で見せるかどうか
    NSBeginAlertSheet(AWStr("書き出しました"), @"OK", AWStr("Finder で表示"), nil, [self window],
                      self, @selector(exportDoneSheetDidEnd:returnCode:contextInfo:), NULL,
                      [path retain], @"%@", [path lastPathComponent]);
}

- (void)exportDoneSheetDidEnd:(NSWindow *)sheet returnCode:(int)returnCode contextInfo:(void *)contextInfo
{
    NSString *path = (NSString *)contextInfo;
    if (returnCode == NSAlertAlternateReturn) {
        [[NSWorkspace sharedWorkspace] selectFile:path inFileViewerRootedAtPath:@""];
    }
    [path release];
}

#pragma mark 日記モード

// 日記の目次を作り、今の月だけを開いておく
- (void)prepareDiary
{
    [diaryHeadings release];
    diaryHeadings = [[AWDiary diaryHeadings] retain];

    // 今の年と月だけを開き、ほかの年・月は閉じておく（見出しの経路は「2026年/11月」の形）
    NSString *path = [[[self document] fileURL] path];
    NSString *currentYear = [AWDiary yearTitleOfFile:path];
    NSString *currentMonth = [AWDiary shortMonthTitleOfFile:path];
    NSMutableArray *collapse = [NSMutableArray array];
    NSString *year = nil;
    unsigned int i;
    for (i = 0; i < [diaryHeadings count]; i++) {
        AWHeading *heading = [diaryHeadings objectAtIndex:i];
        if ([heading level] == 1) {
            year = [heading title];
            if (![year isEqualToString:currentYear]) {
                [collapse addObject:year];
            }
        } else if ([heading level] == 2 && year != nil) {
            if (![year isEqualToString:currentYear] || ![[heading title] isEqualToString:currentMonth]) {
                [collapse addObject:[NSString stringWithFormat:@"%@/%@", year, [heading title]]];
            }
        }
    }
    [outlineController addCollapsedPaths:collapse];
    [self layoutPanes];   // カード欄を外す
}

// 見出し一覧で、今開いている日を選んだ状態にする
- (void)selectCurrentDiaryDay
{
    [outlineController selectItemWithFilePath:[[[self document] fileURL] path]];
}

// 日記を開いたあと：その日の終わり（続きを書く位置）へ移る
- (void)performInitialDiaryJump
{
    unsigned int length = [[textView textStorage] length];
    [textView setSelectedRange:NSMakeRange(length, 0)];
    [textView scrollRangeToVisible:NSMakeRange(length, 0)];
    [[self window] makeFirstResponder:textView];
    [self selectCurrentDiaryDay];
}

// 別の日のページに切り替える。今の日は保存してから閉じる
- (void)showDiaryFile:(NSString *)path
{
    if (switchingFile) {
        return;
    }
    [self exitFocusMode];   // ウインドウを閉じて切り替えることがあるので、先に集中モードを終える
    [self exitVerticalReading];
    AWDocument *current = (AWDocument *)[self document];
    NSString *currentPath = [[[current fileURL] path] stringByStandardizingPath];
    if ([[path stringByStandardizingPath] isEqualToString:currentPath]) {
        [self performInitialDiaryJump];   // 同じ日：続きを書く位置へ
        return;
    }

    // 今の日を保存する（日記は切り替えるたびに保存しておく）
    NSError *error = nil;
    if ([current isDocumentEdited]) {
        if (![current saveToURL:[current fileURL] ofType:[current fileType]
               forSaveOperation:NSSaveOperation error:&error]) {
            if (error != nil) {
                [current presentError:error];
            }
            return;
        }
    }

    NSDocumentController *controller = [NSDocumentController sharedDocumentController];
    NSURL *url = [NSURL fileURLWithPath:path];
    NSDocument *target = [controller documentForURL:url];
    if (target != nil) {
        // もう開いている日：そのウインドウを前に出す
        [[[target windowControllers] lastObject] showWindow:self];
    } else {
        target = [controller openDocumentWithContentsOfURL:url display:NO error:&error];
        if (target == nil) {
            if (error != nil) {
                [controller presentError:error];
            }
            return;
        }
        [target makeWindowControllers];
        NSWindowController *targetController = [[target windowControllers] lastObject];
        [[targetController window] setFrame:[[self window] frame] display:NO];   // 同じ場所・大きさに出す
        [target showWindows];
    }

    // 今の日のウインドウを閉じる。この処理の途中で閉じると落ちるので、ひと呼吸おく
    switchingFile = YES;
    [current performSelector:@selector(close) withObject:nil afterDelay:0];
}

// ⌘D：今日のページを開く（まだなければ天気を聞いて作る）
- (IBAction)insertToday:(id)sender
{
    [AWDiary openDiary];
}

// 下の欄の「文章｜日記」が押された。
// 今の書類を保存してから、同じ場所に切り替え先を開き、今のウインドウを閉じる
- (void)modeChanged:(id)sender
{
    int wanted = [modeControl selectedSegment];
    [modeControl setSelectedSegment:diaryMode ? 1 : 0];   // 切り替わるまでは今の表示のまま
    if ((wanted == 1) == diaryMode || switchingFile) {
        return;
    }
    pendingMode = wanted;

    AWDocument *current = (AWDocument *)[self document];
    if (![current isDocumentEdited]) {
        [self finishModeSwitch];
        return;
    }
    if ([current fileURL] != nil) {
        // 保存先が決まっている：そのまま保存する
        NSError *error = nil;
        if (![current saveToURL:[current fileURL] ofType:[current fileType]
               forSaveOperation:NSSaveOperation error:&error]) {
            if (error != nil) {
                [current presentError:error];
            }
            return;
        }
        [self finishModeSwitch];
        return;
    }
    // まだ保存先が無い：保存の画面を出し、保存できたら切り替える
    [current saveDocumentWithDelegate:self
                      didSaveSelector:@selector(document:didSaveForSwitch:contextInfo:)
                          contextInfo:NULL];
}

- (void)document:(NSDocument *)document didSaveForSwitch:(BOOL)didSave contextInfo:(void *)contextInfo
{
    if (didSave) {
        [self finishModeSwitch];
    }
}

- (void)finishModeSwitch
{
    NSDocument *current = [self document];
    NSValue *frame = [NSValue valueWithRect:[[self window] frame]];
    NSDocumentController *controller = [NSDocumentController sharedDocumentController];
    NSDocument *target = nil;
    NSError *error = nil;

    if (pendingMode == 1) {
        target = [AWDiary openDiaryWithFrame:frame];
    } else {
        // 前回の文章（無ければ白紙）
        NSString *last = [[NSUserDefaults standardUserDefaults] stringForKey:AW_KEY_LAST_DOCUMENT];
        if (last != nil && [[NSFileManager defaultManager] fileExistsAtPath:last]) {
            NSURL *url = [NSURL fileURLWithPath:last];
            target = [controller documentForURL:url];
            if (target == nil) {
                target = [controller openDocumentWithContentsOfURL:url display:NO error:&error];
            }
        } else {
            target = [controller openUntitledDocumentAndDisplay:NO error:&error];
        }
        if (target == nil) {
            if (error != nil) {
                [controller presentError:error];
            }
            return;
        }
        if ([[target windowControllers] count] == 0) {
            [target makeWindowControllers];
        }
        NSWindowController *targetController = [[target windowControllers] lastObject];   // 型をはっきり書く
        [[targetController window] setFrame:[frame rectValue] display:NO];
        [target showWindows];
    }

    if (target == nil || target == current) {
        return;
    }
    // 今のウインドウを閉じる（保存は済んでいる）。この処理の途中で閉じると落ちるので、ひと呼吸おく
    switchingFile = YES;
    [current performSelector:@selector(close) withObject:nil afterDelay:0];
}

// このウインドウが前に来たら、次に起動したときのために「文章か日記か」と文章の場所を覚えておく
- (void)windowDidBecomeKey:(NSNotification *)notification
{
    if ([notification object] != [self window]) {
        return;   // 集中モードのウインドウ
    }
    if (focusWindow != nil) {
        // 環境設定を閉じたときなどに、後ろの元のウインドウが前に来ることがある。
        // 集中モードは終えずに、集中モードの画面を前に出し直す（終えるのは Esc・⌘⌃F・確認の画面が出るときだけ）
        [focusWindow performSelector:@selector(makeKeyAndOrderFront:) withObject:nil afterDelay:0];
    }
    if (!diaryMode && leftMode == 1 && outlineVisible) {
        [self refreshFileList];   // ほかのアプリや Finder で原稿が増えた・消えたかもしれない
    }
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    if (diaryMode) {
        [ud setObject:@"diary" forKey:AW_KEY_LAST_MODE];
    } else {
        [ud setObject:@"writing" forKey:AW_KEY_LAST_MODE];
        NSString *path = [[[self document] fileURL] path];
        if (path != nil) {
            [ud setObject:path forKey:AW_KEY_LAST_DOCUMENT];
        }
    }
}

#pragma mark NSSplitView の delegate

// ウインドウの大きさが変わったとき：左の欄の幅はそのまま、本文欄で調整する
- (void)splitView:(NSSplitView *)sender resizeSubviewsWithOldSize:(NSSize)oldSize
{
    [self layoutPanes];
}

// 仕切りをドラッグしたとき：幅を覚えておく
- (void)splitViewDidResizeSubviews:(NSNotification *)notification
{
    if (layingOut) {
        return;
    }
    if (outlineVisible) {
        outlineWidth = [outlinePane frame].size.width;
    }
    if (cardVisible && !diaryMode) {
        cardWidth = [cardPane frame].size.width;
    }
    [self saveLayoutDefaults];
}

// 仕切りをドラッグできる範囲（左の欄が狭くなりすぎないように）
- (CGFloat)splitView:(NSSplitView *)sender constrainMinCoordinate:(CGFloat)proposedMin ofSubviewAt:(NSInteger)offset
{
    NSView *left = [[sender subviews] objectAtIndex:offset];
    return [left frame].origin.x + AW_PANE_MIN_WIDTH;
}

// 仕切りをドラッグできる範囲（右の欄が狭くなりすぎないように）
- (CGFloat)splitView:(NSSplitView *)sender constrainMaxCoordinate:(CGFloat)proposedMax ofSubviewAt:(NSInteger)offset
{
    NSView *right = [[sender subviews] objectAtIndex:offset + 1];
    float minWidth = (right == textPane || right == readingView) ? AW_TEXT_MIN_WIDTH : AW_PANE_MIN_WIDTH;
    return NSMaxX([right frame]) - minWidth;
}

#pragma mark 本文

// 書類の NSTextStorage を本文欄につなぐ
- (void)attachTextStorage
{
    NSTextStorage *storage = [(AWDocument *)[self document] textStorage];
    NSTimeInterval start = AWNow();

    [[textView layoutManager] replaceTextStorage:storage];
    [textView setSelectedRange:NSMakeRange(0, 0)];
    [self applyLayoutOrientation];   // 縦書きで書く設定なら縦書きに（10.7 以降だけ）

    // 見出し行を太字にする。以後は本文が変わるたびに、変わった行だけを直す
    [storage setDelegate:(id)self];
    [storage beginEditing];
    [self applyHeadingStyleInRange:NSMakeRange(0, [storage length])];
    [storage endEditing];

    // Tiger では、本文をつなぎ替えると「これから打つ字の書式」が消えるので、つないだあとで付け直す。
    // 消えたままだと、新しい原稿に打った字に色と行間が付かず、夜の紺の上に黒い字で出る（2026-12-19、G4 で開発者が気づいた）
    [textView setTypingAttributes:[AWDocument defaultTextAttributes]];

    NSLog(@"[AW] attach text view: %.3f sec", AWNow() - start);

    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:self
               selector:@selector(textStorageDidChange:)
                   name:NSTextStorageDidProcessEditingNotification
                 object:storage];
    [center addObserver:self
               selector:@selector(textAttributesDidChange:)
                   name:AWTextAttributesDidChangeNotification
                 object:nil];
    [center addObserver:self
               selector:@selector(appearanceDidChange:)
                   name:AWAppearanceDidChangeNotification
                 object:nil];

    // 日記フォルダの日のファイルなら日記モードにする
    diaryMode = [AWDiary isDiaryFile:[[[self document] fileURL] path]];
    [modeControl setSelectedSegment:diaryMode ? 1 : 0];
    if (diaryMode) {
        [self prepareDiary];
    }
    [self applyLeftMode];
    [self refreshFileList];
    [self updateHeadings];
    if (diaryMode) {
        // ウインドウが出てから、その日の終わり（続きを書く位置）へ移る
        [self performSelector:@selector(performInitialDiaryJump) withObject:nil afterDelay:0];
    }
}

// 環境設定でフォントや行間が変わったら、本文全体に反映する
- (void)textAttributesDidChange:(NSNotification *)notification
{
    NSTimeInterval start = AWNow();
    NSTextStorage *storage = [textView textStorage];
    NSDictionary *attributes = [AWDocument defaultTextAttributes];

    [storage beginEditing];
    [storage setAttributes:attributes range:NSMakeRange(0, [storage length])];
    [storage endEditing];
    [textView setTypingAttributes:attributes];
    [self applyFocusLayout];   // 字の大きさで、集中モードの本文の幅が変わる
    if ([self writesVertically]) {
        // 字の大きさで、縦書きの 1 行の長さが変わる
        [self applyLineLength:[[NSUserDefaults standardUserDefaults] integerForKey:AW_KEY_VERTICAL_CHARS]];
    }
    [textView scrollRangeToVisible:[textView selectedRange]];   // カーソルの位置を見失わないように

    NSLog(@"[AW] apply font: %.3f sec", AWNow() - start);
}

// 環境設定で紙の色や余白が変わったら、本文欄に反映する（字の並べ直しはしない）
- (void)appearanceDidChange:(NSNotification *)notification
{
    [textView setBackgroundColor:[AWDocument paperColor]];
    [[textView enclosingScrollView] setNeedsDisplay:YES];   // 縦書きの左右の余白も紙の色で塗り直す
    [(AWTextView *)textView setGridColor:[AWDocument gridColor]];
    [textView setInsertionPointColor:[AWDocument textColor]];
    [(AWTextView *)textView setThinText:[AWDocument isNightPaper]];   // 夜は字が太って見えないように
    [textView setSelectedTextAttributes:[NSDictionary dictionaryWithObject:[AWDocument selectionColor]
                                                                    forKey:NSBackgroundColorAttributeName]];
    [textView setTextContainerInset:[AWDocument textInset]];
    [textView setContinuousSpellCheckingEnabled:[AWDocument spellCheckEnabled]];
    // フォーカスとタイプライター風スクロール（メニューで変えたときも、この知らせで全部のウインドウに伝わる）
    [focusHighlighter setMode:[[NSUserDefaults standardUserDefaults] integerForKey:AW_KEY_FOCUS_MODE]];
    [focusHighlighter refresh];   // 紙の色が変わると薄い字の色も変わる
    [self updateTypewriterPadding];
    [self applyLayoutOrientation];   // 縦書き／横書き
    // 見出し一覧・カード欄・上の帯も、紙の色に合わせる（夜は全体を紺に）
    [outlineController applyAppearance];
    [fileListController applyAppearance];
    [self applyControlAppearance];
    [self layoutFrame];
    [self applyFrameAppearance];
    [self updateGoal];   // 目標の字の色も、地の色に合わせる
    [cardController applyAppearance];
    [splitView setNeedsDisplay:YES];
    [self applyFocusLayout];   // 集中モードの間は、その並べ方にし直す
    [textView setNeedsDisplay:YES];
    if (readingView != nil) {
        // 字の大きさが変わったかもしれないので、今のページの位置のまま並べ直す
        [readingView setText:[[textView textStorage] string] location:[readingView currentLocation]];
    }
}

// 本文が変わるたびに呼ばれる。すぐには計算せず、タイマーを仕掛け直すだけ
- (void)textStorageDidChange:(NSNotification *)notification
{
    if (outlineTimer != nil) {
        [outlineTimer invalidate];
        [outlineTimer release];
    }
    outlineTimer = [[NSTimer scheduledTimerWithTimeInterval:AW_OUTLINE_DELAY
                                                     target:self
                                                   selector:@selector(outlineTimerFired:)
                                                   userInfo:nil
                                                    repeats:NO] retain];
}

- (void)outlineTimerFired:(NSTimer *)timer
{
    [outlineTimer release];
    outlineTimer = nil;
    [self updateHeadings];
    if (readingView != nil) {
        // 読んでいる間に本文が変わった（メニューの「取り消す」など）。今のページの位置のまま並べ直す
        [readingView setText:[[textView textStorage] string] location:[readingView currentLocation]];
    }
}

// 見出しを探し直して一覧を更新し、全体の文字数も数え直す
- (void)updateHeadings
{
    NSString *text = [[textView textStorage] string];

    NSTimeInterval start = AWNow();
    NSArray *headings = [AWOutlineParser headingsInString:text];
    NSTimeInterval parsed = AWNow();
    // 作り直す前の見出し（名前が変わった見出しを見つけて、カードを付け替えるため）
    NSArray *previous = diaryMode ? nil : [[[outlineController headings] retain] autorelease];
    // 原稿を開いた・「保存した状態に戻す」をしたあとの最初の更新では、.cards の短い名前を見出しに付ける
    AWCardStore *store = [(AWDocument *)[self document] cardStore];
    BOOL loadNames = !diaryMode && store != namesStore;
    if (loadNames) {
        [namesStore release];
        namesStore = [store retain];
        [outlineController loadHeadingNames:[store headingNames]];
    }
    // 日記では、本文の見出しの代わりに日記の目次（月と日）を一覧へ出す
    [outlineController setHeadings:(diaryMode ? diaryHeadings : headings)];
    NSTimeInterval shown = AWNow();
    totalCount = [AWOutlineParser countOfString:text range:NSMakeRange(0, [text length])];
    [self updatePageTable];
    NSTimeInterval counted = AWNow();

    NSLog(@"[AW] outline: parse %.4f / list %.4f / count %.4f sec (%u headings)",
          parsed - start, shown - parsed, counted - shown, (unsigned int)[headings count]);

    if (diaryMode) {
        [self selectCurrentDiaryDay];
    } else {
        [outlineController selectHeadingAtLocation:[textView selectedRange].location];
        // 本文で見出しの名前を打ち直したら、結びついたカードを新しい名前に付け替える
        //（⌘Z で戻したときも、同じ仕組みで元の名前に付け替わる）
        // 見出しの経路が変わったら、短い名前の保存の中身も合わせる。本文が未保存の間は、本文を保存するときに一緒に書く
        NSArray *names = [outlineController headingNameEntries];
        if ([names count] + [[store headingNames] count] > 0 && ![names isEqualToArray:[store headingNames]]) {
            [store setHeadingNames:names];
            if (!loadNames && ![[self document] isDocumentEdited]) {
                [(AWDocument *)[self document] cardsDidChange];
            }
        }
        [cardController remapLinksFromHeadings:previous toHeadings:[outlineController headings]];
    }
    [self updateStatus];
    [cardController refreshLinks];   // 本文が変わったので、カードの結びつき先を確かめ直す
}

// 下の欄の文字数を更新する
- (void)updateStatus
{
    NSString *text = [[textView textStorage] string];
    unsigned int length = [text length];
    NSArray *headings = [outlineController headings];
    unsigned int cursor = [textView selectedRange].location;
    int index = [AWOutlineParser indexOfHeadingAtLocation:cursor inHeadings:headings];

    NSString *section;
    if (index < 0) {
        section = @"-";
    } else {
        // 見出し行の次の行から、次の見出しの手前までを数える
        // （見出しの位置は入力中 0.5 秒だけ古いことがあるので、本文の長さを超えないようにする）
        // 型（AWHeading *）をはっきり書く（id のままだと location が小数と取り違えられる）
        AWHeading *heading = [headings objectAtIndex:index];
        unsigned int start = MIN([heading location], length);
        start = NSMaxRange([text lineRangeForRange:NSMakeRange(start, 0)]);
        unsigned int end = length;
        if (index + 1 < (int)[headings count]) {
            AWHeading *next = [headings objectAtIndex:index + 1];
            end = MIN([next location], length);
        }
        unsigned int count = 0;
        if (end > start) {
            count = [AWOutlineParser countOfString:text range:NSMakeRange(start, end - start)];
        }
        section = AWFormatNumber(count);
    }

    if (diaryMode) {
        [goalBar setHidden:YES];
        [goalLabel setHidden:YES];
        // 1 行目の日付の見出しは数えない
        unsigned int bodyStart = NSMaxRange([text lineRangeForRange:NSMakeRange(0, 0)]);
        unsigned int dayCount = [AWOutlineParser countOfString:text
                                                                  range:NSMakeRange(bodyStart, length - bodyStart)];
        [statusField setStringValue:[NSString stringWithFormat:AWStr("この日 %@字"), AWFormatNumber(dayCount)]];
        [focusInfo setCount:dayCount];
        return;
    }
    [self updateGoal];
    [focusInfo setCount:totalCount];
    unsigned int unchecked = [[(AWDocument *)[self document] cardStore] uncheckedCount];
    [statusField setStringValue:[NSString stringWithFormat:AWStr("全体 %@字　／　この見出し内 %@字　／　%u / %u ページ　／　未チェック %u件"),
                                    AWFormatNumber(totalCount), section,
                                    [self pageAtLocation:cursor], totalPages, unchecked]];
}

// 目標字数の表示を更新する（青い線と「12,345 / 20,000字」）
- (void)updateGoal
{
    AWCardStore *store = [(AWDocument *)[self document] cardStore];
    int type = [store targetType];
    int target = [store targetCount];
    if (type == 0 || target <= 0) {
        [goalBar setHidden:YES];
        [goalLabel setHidden:YES];
        return;
    }
    [goalBar setHidden:NO];
    [goalLabel setHidden:NO];
    double percent = 100.0 * (double)totalCount / (double)target;
    [goalBar setDoubleValue:MIN(100.0, percent)];

    NSString *text;
    BOOL darkFrame = (frameView != nil && [AWDocument isNightPaper]);   // 下の欄も紺のとき
    NSColor *color = (frameView != nil) ? [AWDocument frameTextColor] : [NSColor darkGrayColor];
    if (type == 1 && (int)totalCount >= target) {
        text = [NSString stringWithFormat:AWStr("%@字　達成！"), AWFormatNumber(totalCount)];
        color = darkFrame ? [NSColor colorWithCalibratedRed:0.50 green:0.85 blue:0.55 alpha:1.0]
                          : [NSColor colorWithCalibratedRed:0.10 green:0.55 blue:0.15 alpha:1.0];   // 緑
    } else if (type == 2 && (int)totalCount > target) {
        text = [NSString stringWithFormat:AWStr("%@字 オーバー"), AWFormatNumber(totalCount - target)];
        color = darkFrame ? [NSColor colorWithCalibratedRed:1.00 green:0.55 blue:0.50 alpha:1.0]
                          : [NSColor colorWithCalibratedRed:0.80 green:0.10 blue:0.10 alpha:1.0];   // 赤
    } else {
        text = [NSString stringWithFormat:(type == 2) ? AWStr("%@ / %@字以内") : AWStr("%@ / %@字"),
                   AWFormatNumber(totalCount), AWFormatNumber(target)];
    }
    [goalLabel setStringValue:text];
    [goalLabel setTextColor:color];
}

// 「書式 ＞ 目標字数…」：小さな画面をウインドウの上から出す（シート）
- (IBAction)setGoal:(id)sender
{
    if (goalPanel != nil) {
        return;
    }
    AWCardStore *store = [(AWDocument *)[self document] cardStore];
    goalPanel = [[NSPanel alloc] initWithContentRect:NSMakeRect(0, 0, 360, 150)
                                           styleMask:NSTitledWindowMask
                                             backing:NSBackingStoreBuffered
                                               defer:YES];
    NSView *content = [goalPanel contentView];

    NSTextField *title = [[[NSTextField alloc] initWithFrame:NSMakeRect(20, 112, 320, 18)] autorelease];
    [title setEditable:NO];
    [title setBordered:NO];
    [title setDrawsBackground:NO];
    [title setFont:[NSFont boldSystemFontOfSize:13.0]];
    [title setStringValue:AWStr("この原稿の目標字数")];
    [content addSubview:title];

    goalCountField = [[[NSTextField alloc] initWithFrame:NSMakeRect(20, 76, 92, 22)] autorelease];
    [goalCountField setAlignment:NSRightTextAlignment];
    int current = [store targetCount];
    [goalCountField setStringValue:(current > 0) ? [NSString stringWithFormat:@"%d", current] : @"20000"];
    [content addSubview:goalCountField];

    NSTextField *unit = [[[NSTextField alloc] initWithFrame:NSMakeRect(114, 79, 42, 17)] autorelease];
    [unit setEditable:NO];
    [unit setBordered:NO];
    [unit setDrawsBackground:NO];
    [unit setStringValue:AWStr("字")];
    [content addSubview:unit];

    goalTypePopup = [[[NSPopUpButton alloc] initWithFrame:NSMakeRect(158, 73, 190, 26) pullsDown:NO] autorelease];
    [goalTypePopup addItemsWithTitles:[NSArray arrayWithObjects:
                                          AWStr("以上（これだけは書く）"), AWStr("以内（これを超えない）"), nil]];
    [goalTypePopup selectItemAtIndex:([store targetType] == 2) ? 1 : 0];
    [content addSubview:goalTypePopup];

    // ボタン：目標をやめる（tag 2）・キャンセル（tag 0）・OK（tag 1）
    const char *names[3] = { "目標をやめる", "キャンセル", "OK" };
    int tags[3] = { 2, 0, 1 };
    float xs[3] = { 14, 176, 266 };
    float widths[3] = { 120, 90, 80 };
    int i;
    for (i = 0; i < 3; i++) {
        NSButton *button = [[[NSButton alloc] initWithFrame:NSMakeRect(xs[i], 12, widths[i], 32)] autorelease];
        [button setBezelStyle:NSRoundedBezelStyle];
        [button setTitle:AWStr(names[i])];
        [button setTag:tags[i]];
        [button setTarget:self];
        [button setAction:@selector(goalButtonClicked:)];
        if (tags[i] == 1) {
            [button setKeyEquivalent:@"\r"];   // Return で OK
        } else if (tags[i] == 0) {
            [button setKeyEquivalent:@"\033"]; // esc でキャンセル
        }
        [content addSubview:button];
    }
    [goalPanel setInitialFirstResponder:goalCountField];
    [NSApp beginSheet:goalPanel modalForWindow:[self window] modalDelegate:nil didEndSelector:NULL contextInfo:NULL];
}

- (void)goalButtonClicked:(id)sender
{
    int tag = [sender tag];
    AWCardStore *store = [(AWDocument *)[self document] cardStore];
    if (tag == 1) {
        int count = [goalCountField intValue];
        if (count <= 0) {
            NSBeep();   // 字数が入っていない
            return;
        }
        [store setTargetType:([goalTypePopup indexOfSelectedItem] == 1) ? 2 : 1 count:count];
    } else if (tag == 2) {
        [store setTargetType:0 count:0];
    }
    [NSApp endSheet:goalPanel];
    [goalPanel orderOut:nil];
    [goalPanel release];
    goalPanel = nil;
    if (tag != 0) {
        [(AWDocument *)[self document] cardsDidChange];   // .cards に保存する（まだ保存していない原稿は、保存するときに）
        [self updateStatus];
    }
}

// ページ番号の表を作る。段落（改行から改行まで）ごとに、40 字で折り返したら何行になるかを数えて積み上げる。
// 空の行も 1 行。見出しの更新と同じとき（打つのが止まって 0.5 秒後）だけ作る
- (void)updatePageTable
{
    NSString *text = [[textView textStorage] string];
    unsigned int length = [text length];
    if (pageTable == nil) {
        pageTable = [[NSMutableData alloc] init];
    }
    [pageTable setLength:0];
    NSUInteger lineStart = 0, lineEnd = 0, contentsEnd = 0;
    unsigned int lines = 0;
    BOOL japanese = AWIsJapanese();
    while (lineEnd < length) {
        [text getLineStart:&lineStart end:&lineEnd contentsEnd:&contentsEnd forRange:NSMakeRange(lineEnd, 0)];
        AWPageEntry entry;
        entry.start = lineStart;
        entry.linesBefore = lines;
        [pageTable appendBytes:&entry length:sizeof(entry)];
        if (japanese) {
            unsigned int chars = contentsEnd - lineStart;
            lines += (chars == 0) ? 1 : (chars + AW_PAGE_CHARS - 1) / AW_PAGE_CHARS;
        } else {
            // 英語：行ではなく単語の数をためていく
            lines += [AWOutlineParser wordCountOfString:text range:NSMakeRange(lineStart, contentsEnd - lineStart)];
        }
    }
    if (japanese) {
        totalPages = MAX(1, (lines + AW_PAGE_LINES - 1) / AW_PAGE_LINES);
    } else {
        totalPages = MAX(1, (lines + AW_PAGE_WORDS - 1) / AW_PAGE_WORDS);
    }
    [frameView setPageCount:totalPages];   // 長く書くほど、右端の紙が厚くなる
}

// 位置 location が何ページ目か（1 から）
- (unsigned int)pageAtLocation:(unsigned int)location
{
    unsigned int count = [pageTable length] / sizeof(AWPageEntry);
    if (count == 0) {
        return 1;
    }
    const AWPageEntry *entries = (const AWPageEntry *)[pageTable bytes];
    // location を含む段落を、半分ずつ絞り込んで探す
    unsigned int low = 0, high = count - 1;
    while (low < high) {
        unsigned int mid = (low + high + 1) / 2;
        if (entries[mid].start <= location) {
            low = mid;
        } else {
            high = mid - 1;
        }
    }
    unsigned int offset = (location > entries[low].start) ? location - entries[low].start : 0;
    if (!AWIsJapanese()) {
        // 英語：その段落の頭から location までの単語も足す
        NSString *text = [[textView textStorage] string];
        unsigned int end = MIN(location, [text length]);
        unsigned int words = entries[low].linesBefore;
        if (end > entries[low].start) {
            words += [AWOutlineParser wordCountOfString:text range:NSMakeRange(entries[low].start, end - entries[low].start)];
        }
        return MIN(totalPages, words / AW_PAGE_WORDS + 1);
    }
    unsigned int line = entries[low].linesBefore + offset / AW_PAGE_CHARS;
    return MIN(totalPages, line / AW_PAGE_LINES + 1);
}

// カーソルが動いたら、一覧の選択と下の欄を更新する
- (void)textViewDidChangeSelection:(NSNotification *)notification
{
    if (!diaryMode) {
        [outlineController selectHeadingAtLocation:[textView selectedRange].location];
    }
    [self updateStatus];
    // タイプライター風：キーを打って動いたときだけ、行を真ん中に（マウスのクリックでは画面を動かさない）
    if ([[NSApp currentEvent] type] == NSKeyDown) {
        [self centerCaretLine];
    }
    // フォーカスの色は、この打鍵の処理が全部終わってから付ける。
    // 字を打っている最中（本文の書き換えが終わる前）に付けると、後の書き換えの処理で
    // カーソルより後ろの色が外れてしまう（2026-12-16 に iBook で確かめた）
    [NSObject cancelPreviousPerformRequestsWithTarget:focusHighlighter selector:@selector(update) object:nil];
    [focusHighlighter performSelector:@selector(update) withObject:nil afterDelay:0];
}

// 本文がスクロールした：フォーカスの薄い色を、新しく見えた部分にも付ける
- (void)textDidScroll:(NSNotification *)notification
{
    if ([self writesVertically]) {
        // 縦書きでは見えている部分だけを描いているので（AWTextView の drawRect:）、新しく見えた部分を描かせる
        [textView setNeedsDisplayInRect:[textView visibleRect]];
    }
    [focusHighlighter update];
}

#pragma mark 見出し・カードからのジャンプ

- (void)outlineController:(AWOutlineController *)controller
         didChooseHeading:(AWHeading *)heading
                focusText:(BOOL)focusText
{
    if ([heading filePath] != nil) {
        // 日記の日：クリックしたときだけ、その日のページに切り替える
        // （矢印キーで通り過ぎただけでは切り替えない。月の見出しは開閉だけ）
        if (focusText && [[heading filePath] length] > 0) {
            [self showDiaryFile:[heading filePath]];
        }
        return;
    }
    [self jumpToRange:NSMakeRange([heading location], 0) lineAtTop:YES];
    if (focusText) {
        // 縦書きで読んでいる間は、続けて矢印キーでめくれるように縦書きの画面へ
        [[self window] makeFirstResponder:(readingView != nil) ? (NSView *)readingView : textView];
    }
}

// range を選択してスクロールする。
// lineAtTop が YES ならその行を本文欄のいちばん上に、NO なら上から 3 分の 1 あたりに置く
// （カードから飛んだときは、前後の文章も見えるようにするため）
- (void)jumpToRange:(NSRange)range lineAtTop:(BOOL)lineAtTop
{
    NSTimeInterval start = AWNow();
    NSLayoutManager *layoutManager = [textView layoutManager];
    unsigned int length = [[textView textStorage] length];
    unsigned int location = MIN(range.location, length);
    unsigned int selLength = MIN(range.length, length - location);

    [textView setSelectedRange:NSMakeRange(location, selLength)];
    if (readingView != nil) {
        [readingView showPageForLocation:location];   // 縦書きで読んでいる間は、そのページへめくる
        return;
    }

    // 縦書きでは、スクロールした先を並べたときに全体の幅の見積もりが直って位置がずれることがあるので、
    // もう一度測り直してスクロールする（横書きは 1 回でよい）
    int pass, passes = [self writesVertically] ? 2 : 1;
    for (pass = 0; pass < passes; pass++) {
        float y = 0;
        if ([layoutManager numberOfGlyphs] > 0) {
            y = [self lineOffsetOfCharacter:location] - 4.0;
            if (!lineAtTop) {
                y -= NSHeight([textView visibleRect]) / 3.0;
            }
            if (y < 0) {
                y = 0;
            }
        }
        [self scrollLineOffsetToTop:y];
    }

    NSLog(@"[AW] jump: %.4f sec", AWNow() - start);
}

#pragma mark カード欄からの問い合わせ（AWCardController の delegate）

- (NSString *)cardControllerText:(AWCardController *)controller
{
    return [[textView textStorage] string];
}

- (NSArray *)cardControllerHeadings:(AWCardController *)controller
{
    return [outlineController headings];
}

- (NSRange)cardControllerSelection:(AWCardController *)controller
{
    return [textView selectedRange];
}

// カードの結びつき先へ飛び、本文に入力を移す
- (void)cardController:(AWCardController *)controller jumpToRange:(NSRange)range
{
    [self jumpToRange:range lineAtTop:NO];
    [[self window] makeFirstResponder:(readingView != nil) ? (NSView *)readingView : textView];
}

// カードの地や文字をクリックした：本文を結びつき先へ動かして選ぶが、入力はカード（や今の場所）のまま
- (void)cardController:(AWCardController *)controller showRange:(NSRange)range
{
    [self jumpToRange:range lineAtTop:NO];
}

- (void)cardControllerDidChangeCards:(AWCardController *)controller
{
    [self updateStatus];   // 「未チェック ○件」を更新する
}

#pragma mark ウインドウ

- (NSUndoManager *)windowWillReturnUndoManager:(NSWindow *)window
{
    return [[self document] undoManager];
}

- (void)windowWillClose:(NSNotification *)notification
{
    if ([notification object] != [self window]) {
        return;   // 集中モードのウインドウ（閉じずに隠すだけなので、ふつうは来ない）
    }
    [[[self document] undoManager] removeAllActionsWithTarget:self];   // 短い名前の取り消しが、閉じた画面を呼ばないように
    [self exitFocusMode];
    [self exitVerticalReading];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    [outlineTimer invalidate];
    [outlineTimer release];
    outlineTimer = nil;
    [outlineController detach];
    [fileListController detach];
    [focusHighlighter detach];
    [cardController flushPendingSave];
    [cardController detach];
    [splitView setDelegate:nil];
    [textView setDelegate:nil];

    // 書類の本文とのつながりを切る（書類より先にウインドウが消えるため）
    NSLayoutManager *layoutManager = [textView layoutManager];
    if ([[layoutManager textStorage] delegate] == (id)self) {
        [[layoutManager textStorage] setDelegate:nil];
    }
    [[layoutManager textStorage] removeLayoutManager:layoutManager];
}

#pragma mark スペルチェック

// 「編集 ＞ スペル ＞ 入力中にスペルチェック」。設定を覚えて、開いているすべてのウインドウに反映する
- (IBAction)toggleSpellChecking:(id)sender
{
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud setBool:![AWDocument spellCheckEnabled] forKey:AW_KEY_SPELL_CHECK];
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center postNotificationName:AWAppearanceDidChangeNotification object:nil];
}

#pragma mark 縦書きで読む

- (IBAction)toggleVerticalReading:(id)sender
{
    if (readingView != nil) {
        [self exitVerticalReading];
        return;
    }
    if (focusWindow != nil) {
        return;
    }
    // カーソルのある場所のページから読み始める
    readingView = [[AWVerticalView alloc] initWithFrame:[textPane frame]];
    [readingView setDelegate:self];
    [readingView setText:[[textView textStorage] string] location:[textView selectedRange].location];
    [self layoutPanes];
    [[self window] makeFirstResponder:readingView];
}

// 横書きに戻る。読んでいたページの頭にカーソルを置く（読み返して気になったところをすぐ直せるように）
- (void)exitVerticalReading
{
    if (readingView == nil) {
        return;
    }
    unsigned int location = [readingView currentLocation];
    AWVerticalView *old = readingView;
    readingView = nil;
    [self layoutPanes];   // 本文欄を元の場所に戻す
    [old setDelegate:nil];
    [old release];

    unsigned int length = [[textView textStorage] length];
    location = MIN(location, length);
    [textView setSelectedRange:NSMakeRange(location, 0)];
    [self scrollCharacterToTop:location];
    [[self window] makeFirstResponder:textView];
}

// 縦書きの画面の下に出すページ番号。下の欄と同じ数え方にそろえる（画面のページで数えると、画面の大きさで変わるため）
- (NSString *)verticalView:(AWVerticalView *)view pageLabelForLocation:(unsigned int)location
{
    return [NSString stringWithFormat:AWStr("%u / %u ページ"), [self pageAtLocation:location], totalPages];
}

#pragma mark 集中モード

- (BOOL)isInFocusMode
{
    return focusWindow != nil;
}

- (IBAction)toggleFocusMode:(id)sender
{
    if (focusWindow != nil) {
        [self exitFocusMode];
    } else {
        [self enterFocusMode];
    }
}

// 本文欄を、画面いっぱいのウインドウに移す
- (void)enterFocusMode
{
    if (focusWindow != nil || [[self window] attachedSheet] != nil) {
        return;
    }
    NSRange selection = [textView selectedRange];
    NSScreen *screen = [[self window] screen];
    if (screen == nil) {
        screen = [NSScreen mainScreen];
    }
    NSRect frame = [screen frame];

    focusWindow = [[AWFocusWindow alloc] initWithScreen:screen];
    [focusWindow setDelegate:(id)self];   // 取り消し（⌘Z）の記録を書類のものにするため
    [focusWindow setBackgroundColor:[AWDocument paperColor]];
    NSView *content = [focusWindow contentView];

    // 上の帯（字数・時計・電池）
    focusInfo = [[AWFocusInfoView alloc] initWithFrame:NSMakeRect(0, frame.size.height - AW_FOCUS_INFO_HEIGHT,
                                                                  frame.size.width, AW_FOCUS_INFO_HEIGHT)];
    [content addSubview:focusInfo];
    [focusInfo release];   // content が持つ
    [self updateStatus];   // 字数を入れる

    // 本文欄（textPane は retain してあるので、外しても消えない）
    [textPane removeFromSuperview];
    [textPane setFrame:NSMakeRect(0, 0, frame.size.width, frame.size.height - AW_FOCUS_INFO_HEIGHT)];
    [content addSubview:textPane];
    [self applyFocusLayout];

    [AWFocusWindow hideMenuBar];
    [focusWindow makeKeyAndOrderFront:nil];
    [focusWindow makeFirstResponder:textView];
    [textView setSelectedRange:selection];
    [textView scrollRangeToVisible:selection];
    [NSCursor setHiddenUntilMouseMoves:YES];

    // 元のウインドウに確認の画面（保存するか など）が出るときは、見えるように集中モードを終える
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:self
                                             selector:@selector(sheetWillBegin:)
                                                 name:NSWindowWillBeginSheetNotification
                                               object:[self window]];
}

// 本文欄を元のウインドウに戻す
- (void)exitFocusMode
{
    if (focusWindow == nil) {
        return;
    }
    NSRange selection = [textView selectedRange];
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center removeObserver:self
                                                    name:NSWindowWillBeginSheetNotification
                                                  object:[self window]];
    [AWFocusWindow showMenuBar];

    [focusInfo removeFromSuperview];   // 時計のタイマーも止まる
    focusInfo = nil;
    [textPane removeFromSuperview];
    [textView setTextContainerInset:[AWDocument textInset]];

    AWFocusWindow *old = focusWindow;
    focusWindow = nil;   // これで layoutPanes が本文欄を元に並べ直す
    [NSObject cancelPreviousPerformRequestsWithTarget:old];   // 「前に出し直す」の予約が残っていれば取り消す
    [old orderOut:nil];
    [old setDelegate:nil];
    [old release];

    [self layoutPanes];
    [[self window] makeKeyAndOrderFront:nil];
    [[self window] makeFirstResponder:textView];
    [textView setSelectedRange:selection];
    [textView scrollRangeToVisible:selection];
}

// 集中モードの本文の並べ方：字の大きさで決めた幅の段を、画面の真ん中に置く
- (void)applyFocusLayout
{
    if (focusWindow == nil) {
        return;
    }
    [focusWindow setBackgroundColor:[AWDocument paperColor]];
    NSFont *font = [[AWDocument defaultTextAttributes] objectForKey:NSFontAttributeName];
    float size = (font != nil) ? [font pointSize] : 14.0;
    NSNumber *kern = [[AWDocument defaultTextAttributes] objectForKey:NSKernAttributeName];   // 字間（0 なら無い）
    if (kern != nil) {
        size += [kern floatValue];
    }
    if ([self writesVertically]) {
        // 縦書きの余白と行の長さは applyLineLength: で決める（1 行の字数の設定に合わせ、行を上下の真ん中に置く）
        [self applyLineLength:[[NSUserDefaults standardUserDefaults] integerForKey:AW_KEY_VERTICAL_CHARS]];
        [textView setNeedsDisplay:YES];
        return;
    }
    float column = size * AW_FOCUS_COLUMN_CHARS + 10;
    float width = [textPane frame].size.width - [NSScroller scrollerWidth];
    float side = MAX(20.0, floor((width - column) / 2));
    [textView setTextContainerInset:NSMakeSize(side, 48)];
    [textView setNeedsDisplay:YES];
}

- (void)sheetWillBegin:(NSNotification *)notification
{
    [self exitFocusMode];
}

#pragma mark フォーカス・タイプライター風スクロール（2026-12-16）

- (IBAction)setFocusMode:(id)sender
{
    [[NSUserDefaults standardUserDefaults] setInteger:[sender tag] forKey:AW_KEY_FOCUS_MODE];
    [AWDocument appearanceDidChange];   // 開いている全部のウインドウに伝える
}

- (IBAction)toggleTypewriter:(id)sender
{
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    BOOL on = ![ud boolForKey:AW_KEY_TYPEWRITER];
    [ud setBool:on forKey:AW_KEY_TYPEWRITER];
    [AWDocument appearanceDidChange];
    if (on) {
        [self centerCaretLine];   // すぐ真ん中に寄せて、変わったことがわかるように
    }
}

// タイプライター風のときは、本文の下に見えている高さの半分の余白を足す（最後の行も真ん中まで上げられるように）
- (void)updateTypewriterPadding
{
    BOOL on = [[NSUserDefaults standardUserDefaults] boolForKey:AW_KEY_TYPEWRITER] && ![self writesVertically];
    float height = [[[textView enclosingScrollView] contentView] bounds].size.height;
    [(AWTextView *)textView setBottomPadding:on ? height * 0.5f : 0.0f];
}

// カーソルのある行が、本文欄の真ん中に来るようにスクロールする
- (void)centerCaretLine
{
    if (![[NSUserDefaults standardUserDefaults] boolForKey:AW_KEY_TYPEWRITER] || readingView != nil
        || [self writesVertically]) {
        return;   // 縦書きで書いている間は使わない
    }
    [self updateTypewriterPadding];   // ウインドウの大きさや集中モードで、見えている高さが変わっているかもしれない

    NSLayoutManager *layoutManager = [textView layoutManager];
    unsigned int length = [[textView textStorage] length];
    unsigned int location = [textView selectedRange].location;
    NSRect lineRect;
    NSRect extra = [layoutManager extraLineFragmentRect];
    if (location >= length && !NSIsEmptyRect(extra)) {
        lineRect = extra;   // 最後の改行のあとの、まだ字の無い行
    } else if (length == 0 || [layoutManager numberOfGlyphs] == 0) {
        return;
    } else {
        unsigned int index = MIN(location, length - 1);
        NSRange glyphs = [layoutManager glyphRangeForCharacterRange:NSMakeRange(index, 1) actualCharacterRange:NULL];
        lineRect = [layoutManager lineFragmentRectForGlyphAtIndex:glyphs.location effectiveRange:NULL];
    }

    NSScrollView *scrollView = [textView enclosingScrollView];
    NSClipView *clip = [scrollView contentView];
    NSRect bounds = [clip bounds];
    float y = NSMidY(lineRect) + [textView textContainerOrigin].y - bounds.size.height * 0.5f;
    float maxY = MAX(0, [textView frame].size.height - bounds.size.height);
    y = floor(MIN(maxY, MAX(0, y)));
    if (fabs(y - bounds.origin.y) < 1.0f) {
        return;   // もう真ん中
    }
    [clip scrollToPoint:NSMakePoint(bounds.origin.x, y)];
    [scrollView reflectScrolledClipView:clip];
}

// 10.10 以降の部品は透けて描かれるので、夜は紺の上で「見出し｜原稿」の字が暗く読めなかった（2026-12-18）。
// 夜のあいだだけ、macOS の「暗い地用の見た目」で描かせる（NSAppearance は 10.9 から。Tiger では何もしない）
- (void)applyControlAppearance
{
    // 10.5〜10.9：メタル調のウインドウでは、切り替えボタンが自動で立体的な濃い形になり、
    // 押していない方の字が夜の紺の上で読めなかった（2026-12-18、10.7 で開発者が確かめた）。
    // ふつうの白い丸いボタンの形（NSSegmentStyleRounded = 1）にする。Tiger にはこの設定が無いので何もしない
    double appKit = floor(NSAppKitVersionNumber);
    if (appKit >= 949 && appKit < 1343                 // 949 が 10.5、1343 が 10.10
        && [leftModeControl respondsToSelector:@selector(setSegmentStyle:)]) {
        [leftModeControl setValue:[NSNumber numberWithInt:1] forKey:@"segmentStyle"];
    }

    Class appearanceClass = NSClassFromString(@"NSAppearance");
    if (appearanceClass == nil || floor(NSAppKitVersionNumber) < 1343   // 1343 が 10.10
        || ![leftModeControl respondsToSelector:@selector(setAppearance:)]) {
        return;
    }
    id appearance = nil;   // nil ならウインドウと同じ（いつもの明るい見た目）
    if ([AWDocument isNightPaper]) {
        appearance = [appearanceClass performSelector:@selector(appearanceNamed:)
                                           withObject:@"NSAppearanceNameVibrantDark"];
    }
    [leftModeControl performSelector:@selector(setAppearance:) withObject:appearance];
}

#pragma mark 縦書きで書く（10.7 以降。2026-12-17）

- (BOOL)writesVertically
{
    return [(AWTextView *)textView writesVertically];
}

- (IBAction)toggleVerticalLayout:(id)sender
{
    if (![AWTextView canWriteVertically]) {
        return;
    }
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud setBool:![ud boolForKey:AW_KEY_VERTICAL_LAYOUT] forKey:AW_KEY_VERTICAL_LAYOUT];
    [AWDocument appearanceDidChange];   // 開いている全部のウインドウに伝える
}

// 設定に合わせて、本文欄を縦書き／横書きにする。読んでいた場所は変えない
- (void)applyLayoutOrientation
{
    BOOL want = [[NSUserDefaults standardUserDefaults] boolForKey:AW_KEY_VERTICAL_LAYOUT]
                && [AWTextView canWriteVertically];
    int chars = [[NSUserDefaults standardUserDefaults] integerForKey:AW_KEY_VERTICAL_CHARS];
    if (want == [self writesVertically]) {
        [self applyLineLength:want ? chars : 0];   // 字数の設定だけ変わったとき
        return;
    }
    unsigned int top = [self firstVisibleCharacter];
    NSScrollView *scrollView = [textView enclosingScrollView];
    [(AWTextView *)textView setBottomPadding:0];   // タイプライター風の余白は、縦書きでは使わない
    [self applyLineLength:0];   // 向きを変える前に、行の長さを本文欄の幅に戻しておく
    // 縦書きのときは「必要な部分だけ並べる」をやめる。縦書きでこれを使うと、本文を書き換えたあと
    // 並べ方の見積もりのやり直しが延々と続き、1 字ごとに数秒かかった（2026-12-18 に手元で確かめた）
    NSLayoutManager *layoutManager = [textView layoutManager];
    if ([layoutManager respondsToSelector:@selector(setAllowsNonContiguousLayout:)]) {
        [layoutManager setValue:[NSNumber numberWithBool:!want] forKey:@"allowsNonContiguousLayout"];
    }
    // 縦書きのときは「裏で本文の最後まで並べ続ける」もやめ、見える所まで（とジャンプ先まで）だけ並べる。
    // 続けると、1 字打つたびに打った所から最後までを並べ直し、Core 2 Duo では入力が何秒も遅れた（2026-12-18）
    [layoutManager setBackgroundLayoutEnabled:!want];
    [(AWTextView *)textView setWritesVertically:want];
    // 縦書きは右から左へ読み進むので、スクロールバーを横に出す
    [scrollView setHasHorizontalScroller:want];
    [scrollView setHasVerticalScroller:!want];
    // 本文欄の大きさを、見えている枠に合わせ直す。横書きの本文欄は縦にとても長いので、
    // そのまま縦書きにすると、その長さが 1 行の長さになってしまう（行が折り返さない）
    NSSize visible = [scrollView contentSize];
    NSRect frame = [textView frame];
    if (want) {
        frame.size.height = visible.height;
    } else {
        frame.size.width = visible.width;
    }
    [textView setFrame:frame];
    [self applyLineLength:want ? chars : 0];
    if (!want) {
        // 縦書きでは呼ばない。全文を並べさせることになり、High Sierra の Core 2 Duo で切り替えに 3 秒かかった。
        // 縦書きの本文欄は、並べた分だけ自然に伸びる
        [textView sizeToFit];
    }
    [self scrollCharacterToTop:top];
    [self updateTypewriterPadding];
    [self applyFocusLayout];
    [focusHighlighter refresh];
}

// 1 行の字数を chars 字にする（0 なら本文欄の幅いっぱい）。縦書きで使う（小説の 1 行の字数を意識して書けるように）。
// 字数を決めておくと、ウインドウの大きさを変えても行を並べ直さなくてよいので、軽くもなる
- (void)applyLineLength:(int)chars
{
    NSTextContainer *container = [textView textContainer];
    float padding = [container lineFragmentPadding];
    BOOL vertical = [self writesVertically];
    AWTextScrollView *scrollView = (AWTextScrollView *)[textView enclosingScrollView];
    NSSize baseInset = [AWDocument textInset];   // 横書きの余白（width が左右、height が上下）
    NSSize inset = baseInset;
    float width;

    if (vertical) {
        // 縦書きのあいだ本文欄の中の座標は 90 度回っているので、余白の width が見た目の上下、height が見た目の左右になる。
        // 左右の余白は本文欄の中ではなく、スクロールビューの左右に付ける（スクロールした途中でも右の端に余白が残るように）。
        // 広さは 1 行分（字の大きさ＋行間）。画面をなるべく広く使うため（2026-12-18、開発者の希望）
        inset.height = 0;
        NSDictionary *lineAttributes = [AWDocument defaultTextAttributes];
        NSFont *lineFont = [lineAttributes objectForKey:NSFontAttributeName];
        NSParagraphStyle *lineStyle = [lineAttributes objectForKey:NSParagraphStyleAttributeName];
        float oneLine = (lineFont != nil) ? [lineFont pointSize] : 14.0f;   // nil に小数を尋ねない
        if (lineStyle != nil) {
            oneLine += [lineStyle lineSpacing];
        }
        oneLine = MIN(MAX(oneLine, 12.0f), baseInset.width);
        [scrollView setSideMargin:(focusWindow != nil) ? 48.0f : floor(oneLine)];
        float available = [scrollView contentSize].height;   // 見た目の高さ
        float minimum = baseInset.height;   // 上下の余白の最小
        if (chars > 0) {
            NSDictionary *attributes = [AWDocument defaultTextAttributes];
            NSFont *font = [attributes objectForKey:NSFontAttributeName];
            float advance = (font != nil) ? [font pointSize] : 14.0;   // 縦書きの和文は 1 字が字の大きさの高さ
            NSNumber *kern = [attributes objectForKey:NSKernAttributeName];   // 字間（nil に小数を尋ねない）
            if (kern != nil) {
                advance += [kern floatValue];
            }
            // ちょうど chars 字入り、chars + 1 字目は入らない長さ（半字分の余裕をとる）
            width = advance * chars + padding * 2 + advance * 0.5f;
            // 字が大きくて画面の高さに入りきらないときは、入る字数で折り返す（はみ出すと縦にはスクロールできないため）
            width = MIN(width, available - minimum * 2);
            width = MAX(width, 50.0f);
            // 上下の余白を同じにして、行を真ん中に置く
            inset.width = MAX(minimum, floor((available - width) / 2));
            [container setWidthTracksTextView:NO];
        } else {
            inset.width = minimum;
            width = MAX(available - inset.width * 2, 50.0f);
            [container setWidthTracksTextView:YES];
        }
    } else {
        [scrollView setSideMargin:0];
        // 横書き：本文欄の幅に合わせる（集中モードの余白は、このあと applyFocusLayout が付け直す）
        width = MAX(NSWidth([textView bounds]) - inset.width * 2, 50.0f);
        [container setWidthTracksTextView:YES];
    }
    NSSize current = [textView textContainerInset];
    if (fabs(current.width - inset.width) > 0.1 || fabs(current.height - inset.height) > 0.1) {
        [textView setTextContainerInset:inset];
    }
    if (fabs([container containerSize].width - width) > 0.1) {
        [container setContainerSize:NSMakeSize(width, FLT_MAX)];
    }
}

// 本文欄の枠の大きさが変わった（ウインドウの大きさ・集中モード）：縦書きなら、行の長さと上下の余白を計算し直す
- (void)textPaneDidResize:(NSNotification *)notification
{
    if ([self writesVertically]) {
        [self applyLineLength:[[NSUserDefaults standardUserDefaults] integerForKey:AW_KEY_VERTICAL_CHARS]];
    }
}

- (IBAction)setVerticalChars:(id)sender
{
    [[NSUserDefaults standardUserDefaults] setInteger:[sender tag] forKey:AW_KEY_VERTICAL_CHARS];
    [AWDocument appearanceDidChange];   // 開いている全部のウインドウに伝える
}

#pragma mark 原稿一覧・原稿の切り替え（2026-12-15）

- (NSString *)manuscriptFolder
{
    NSString *path = [[[self document] fileURL] path];
    if (path != nil && ![AWDiary isDiaryFile:path]) {
        return [path stringByDeletingLastPathComponent];
    }
    // まだ保存していない原稿：前回の原稿のフォルダ、無ければ「書類」
    NSString *last = [[NSUserDefaults standardUserDefaults] stringForKey:AW_KEY_LAST_DOCUMENT];
    if (last != nil && [[NSFileManager defaultManager] fileExistsAtPath:last]) {
        return [last stringByDeletingLastPathComponent];
    }
    return [NSHomeDirectory() stringByAppendingPathComponent:@"Documents"];
}

// 保存や「別名で保存」でファイルの名前・場所が変わったとき（題名を付け直すときに呼ばれる）。原稿一覧も直す
- (void)synchronizeWindowTitleWithDocumentName
{
    [super synchronizeWindowTitleWithDocumentName];
    [self refreshFileList];
}

- (void)openManuscript:(NSString *)path
{
    if (switchingFile || path == nil) {
        return;
    }
    AWDocument *current = (AWDocument *)[self document];
    NSString *currentPath = [[[current fileURL] path] stringByStandardizingPath];
    if (currentPath != nil && [[path stringByStandardizingPath] isEqualToString:currentPath]) {
        return;   // 今の原稿
    }
    NSDocumentController *controller = [NSDocumentController sharedDocumentController];
    NSURL *url = [NSURL fileURLWithPath:path];
    NSDocument *target = [controller documentForURL:url];
    if (target != nil) {
        // もうほかのウインドウで開いている：そのウインドウを前に出す（今のウインドウはそのまま）
        [[[target windowControllers] lastObject] showWindow:self];
        return;
    }

    [self exitFocusMode];   // ウインドウを閉じて切り替えるので、先に集中モード・縦書きを終える
    [self exitVerticalReading];

    // 今の原稿を保存する（切り替えるたびに保存する。日記と同じ）。
    // まだ保存していない原稿に何か書いてあれば、閉じずに残し、選んだ原稿は別のウインドウで開く
    BOOL closeCurrent = YES;
    NSError *error = nil;
    if ([current fileURL] != nil) {
        if ([current isDocumentEdited]
            && ![current saveToURL:[current fileURL] ofType:[current fileType]
                  forSaveOperation:NSSaveOperation error:&error]) {
            if (error != nil) {
                [current presentError:error];
            }
            return;
        }
    } else if ([current isDocumentEdited]) {
        closeCurrent = NO;
    }

    target = [controller openDocumentWithContentsOfURL:url display:NO error:&error];
    if (target == nil) {
        if (error != nil) {
            [controller presentError:error];
        }
        return;
    }
    if ([[target windowControllers] count] == 0) {
        [target makeWindowControllers];
    }
    if (closeCurrent) {
        NSWindowController *targetController = [[target windowControllers] lastObject];   // 型をはっきり書く
        [[targetController window] setFrame:[[self window] frame] display:NO];   // 同じ場所・大きさに出す
    }
    [target showWindows];

    if (closeCurrent) {
        // 今のウインドウを閉じる。この処理の途中で閉じると落ちるので、ひと呼吸おく
        switchingFile = YES;
        [current performSelector:@selector(close) withObject:nil afterDelay:0];
    }
}

// 原稿一覧で原稿が選ばれた
- (void)fileList:(AWFileListController *)controller didChoosePath:(NSString *)path
{
    // 一覧のクリックの処理が終わってから切り替える（途中でウインドウを閉じると落ちるため）
    [self performSelector:@selector(openManuscript:) withObject:path afterDelay:0];
}

// ⌘⇧O：原稿をすばやく開く
- (IBAction)openQuickly:(id)sender
{
    if (quickOpen != nil || newFilePanel != nil || readingView != nil) {
        return;
    }
    NSString *folder = [self manuscriptFolder];
    NSArray *candidates = [AWQuickOpen candidatesForFolder:folder currentPath:[[[self document] fileURL] path]];
    quickOpen = [[AWQuickOpen alloc] initWithCandidates:candidates folder:folder];
    [quickOpen setDelegate:self];
    [quickOpen beginSheetForWindow:[self window]];
}

- (void)quickOpen:(AWQuickOpen *)sender didChoosePath:(NSString *)path
{
    [quickOpen setDelegate:nil];
    [quickOpen autorelease];   // まだ quickOpen の処理の途中なので、すぐには消さない
    quickOpen = nil;
    if (path != nil) {
        [self performSelector:@selector(openManuscript:) withObject:path afterDelay:0];
    }
}

// 「新規＋」：原稿一覧のフォルダに新しい原稿を作る。名前を聞く小さな画面を出す
- (IBAction)newManuscript:(id)sender
{
    if (newFilePanel != nil || quickOpen != nil || diaryMode) {
        return;
    }
    NSString *folder = [self manuscriptFolder];
    newFilePanel = [[NSPanel alloc] initWithContentRect:NSMakeRect(0, 0, 380, 168)
                                              styleMask:NSTitledWindowMask
                                                backing:NSBackingStoreBuffered
                                                  defer:YES];
    NSView *content = [newFilePanel contentView];

    NSTextField *title = [[[NSTextField alloc] initWithFrame:NSMakeRect(20, 130, 340, 18)] autorelease];
    [title setEditable:NO];
    [title setSelectable:NO];
    [title setBordered:NO];
    [title setDrawsBackground:NO];
    [title setFont:[NSFont boldSystemFontOfSize:13.0]];
    [title setStringValue:AWStr("新しい原稿の名前")];
    [content addSubview:title];

    newFileField = [[[NSTextField alloc] initWithFrame:NSMakeRect(20, 98, 340, 22)] autorelease];
    [newFileField setStringValue:AWStr("無題")];
    [content addSubview:newFileField];

    // どこに作るかと、.md の決まりを小さく添える（2 行目は、うまくいかなかったときの知らせにも使う）
    NSTextField *note = [[[NSTextField alloc] initWithFrame:NSMakeRect(20, 52, 340, 40)] autorelease];
    [note setEditable:NO];
    [note setSelectable:NO];
    [note setBordered:NO];
    [note setDrawsBackground:NO];
    [note setFont:[NSFont systemFontOfSize:10.0]];
    [note setTextColor:[NSColor grayColor]];
    [note setTag:100];
    [note setStringValue:[NSString stringWithFormat:AWStr("フォルダ：%@\n名前の最後に .md を付けると Markdown のファイルになります。"),
                                   [folder stringByAbbreviatingWithTildeInPath]]];
    [content addSubview:note];

    NSButton *cancel = [[[NSButton alloc] initWithFrame:NSMakeRect(186, 12, 90, 32)] autorelease];
    [cancel setBezelStyle:NSRoundedBezelStyle];
    [cancel setTitle:AWStr("キャンセル")];
    [cancel setKeyEquivalent:@"\033"];   // esc
    [cancel setTag:0];
    [cancel setTarget:self];
    [cancel setAction:@selector(newFileButtonClicked:)];
    [content addSubview:cancel];

    NSButton *create = [[[NSButton alloc] initWithFrame:NSMakeRect(276, 12, 90, 32)] autorelease];
    [create setBezelStyle:NSRoundedBezelStyle];
    [create setTitle:AWStr("作成")];
    [create setKeyEquivalent:@"\r"];
    [create setTag:1];
    [create setTarget:self];
    [create setAction:@selector(newFileButtonClicked:)];
    [content addSubview:create];

    [newFilePanel setInitialFirstResponder:newFileField];
    [NSApp beginSheet:newFilePanel modalForWindow:[self window] modalDelegate:nil didEndSelector:NULL contextInfo:NULL];
    [newFileField selectText:nil];   // 「無題」を選んでおき、そのまま打てば置き換わるように
}

- (void)closeNewFilePanel
{
    [NSApp endSheet:newFilePanel];
    [newFilePanel orderOut:nil];
    [newFilePanel autorelease];   // ボタンの処理の途中なので、すぐには消さない
    newFilePanel = nil;
    newFileField = nil;
}

- (void)newFileButtonClicked:(id)sender
{
    if ([sender tag] == 0) {
        [self closeNewFilePanel];
        return;
    }
    NSTextField *note = [[newFilePanel contentView] viewWithTag:100];
    NSString *name = [[newFileField stringValue]
                         stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([name length] == 0 || [name hasPrefix:@"."]
        || [name rangeOfString:@"/"].location != NSNotFound || [name rangeOfString:@":"].location != NSNotFound) {
        NSBeep();
        [note setTextColor:[NSColor redColor]];
        [note setStringValue:AWStr("名前に「/」「:」は使えません。先頭に「.」も付けられません。")];
        return;
    }
    // .txt・.md などが付いていなければ .txt にする
    if (![AWFileListController isManuscriptPath:name]) {
        name = [name stringByAppendingPathExtension:@"txt"];
    }
    NSString *path = [[self manuscriptFolder] stringByAppendingPathComponent:name];
    if ([[NSFileManager defaultManager] fileExistsAtPath:path]) {
        NSBeep();
        [note setTextColor:[NSColor redColor]];
        [note setStringValue:AWStr("同じ名前の原稿がもうあります。別の名前にしてください。")];
        return;
    }
    if (![[NSData data] writeToFile:path atomically:YES]) {
        NSBeep();
        [note setTextColor:[NSColor redColor]];
        [note setStringValue:AWStr("原稿を作れませんでした（フォルダに書き込めません）。")];
        return;
    }
    [self closeNewFilePanel];
    [self refreshFileList];
    [self performSelector:@selector(openManuscript:) withObject:path afterDelay:0];
}

@end
