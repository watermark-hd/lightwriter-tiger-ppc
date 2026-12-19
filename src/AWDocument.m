// AWDocument.m

#import "AWDocument.h"
#import "AWWindowController.h"
#import "AWCardStore.h"
#import "AWCommon.h"
#import "AWDiary.h"
#import "AWBackup.h"

NSString *AWAppearanceDidChangeNotification = @"AWAppearanceDidChangeNotification";
NSString *AWTextAttributesDidChangeNotification = @"AWTextAttributesDidChange";
NSString *AWCardsDidReloadNotification = @"AWCardsDidReload";

// 作った書式をしまっておく（毎回作ると遅いので）
static NSDictionary *sTextAttributes = nil;

@interface AWDocument (Private)
- (void)textStorageDidProcessEditing:(NSNotification *)notification;
- (void)backupTimerFired:(NSTimer *)timer;
@end

@implementation AWDocument

+ (void)initialize
{
    // 設定の初期値：ヒラギノ明朝 Pro W3、14pt、行間 8pt、白い紙、余白ふつう、バックアップは 3 分ごと
    // 英語の表示では、英字がきれいな Palatino（Tiger から入っている本向けの書体）にする
    NSDictionary *defaults = [NSDictionary dictionaryWithObjectsAndKeys:
                                 AWIsJapanese() ? @"HiraMinPro-W3" : @"Palatino-Roman", AW_KEY_FONT_NAME,
                                 [NSNumber numberWithFloat:14.0], AW_KEY_FONT_SIZE,
                                 [NSNumber numberWithFloat:8.0], AW_KEY_LINE_SPACING,
                                 [NSNumber numberWithFloat:0.0], AW_KEY_LETTER_SPACING,
                                 [NSNumber numberWithInt:0], AW_KEY_PAPER_COLOR,
                                 [NSNumber numberWithInt:1], AW_KEY_TEXT_MARGIN,
                                 [NSNumber numberWithInt:0], AW_KEY_GRID_LINES,
                                 // 10.6 以降の Mac は画面が細かく、12 ポイントでは小さく見えるので、最初は「大きめ」にする
                                 [NSNumber numberWithInt:(floor(NSAppKitVersionNumber) >= 1038) ? 1 : 0], AW_KEY_PANE_FONT,
                                 [NSNumber numberWithBool:YES], AW_KEY_PAGE_EDGES,
                                 [NSNumber numberWithBool:!AWIsJapanese()], AW_KEY_SPELL_CHECK,
                                 [NSNumber numberWithInt:180], AW_KEY_BACKUP_INTERVAL,
                                 nil];
    [[NSUserDefaults standardUserDefaults] registerDefaults:defaults];
}

// 夜の紺。shift を足すと少し明るく（＋）・暗く（−）なる（見出し一覧・帯などを本文と少し違う紺にするため）。
// 10.6 以降は画面の明るさの扱い（ガンマ 2.2。Tiger は 1.8）が違い、同じ色でも薄く見えるので、
// 10.6 以降では紺を濃くする（2026-12-18、High Sierra と新しい Mac で薄く見えると開発者が確かめた）
static NSColor *AWNavy(float shift)
{
    float scale = (floor(NSAppKitVersionNumber) >= 1038) ? 0.70f : 1.0f;   // 1038 が 10.6
    return [NSColor colorWithCalibratedRed:0.110f * scale + shift
                                     green:0.145f * scale + shift
                                      blue:0.255f * scale + shift
                                     alpha:1.0];
}

+ (NSColor *)paperColor
{
    switch ([[NSUserDefaults standardUserDefaults] integerForKey:AW_KEY_PAPER_COLOR]) {
    case 0:
        return [NSColor whiteColor];
    case 2:
        return [NSColor colorWithCalibratedRed:0.945 green:0.972 blue:0.930 alpha:1.0];   // 薄緑
    case 3:
        return AWNavy(0.0f);   // 夜（アイコンの夜空のような紺）
    default:
        return [NSColor colorWithCalibratedRed:0.990 green:0.975 blue:0.930 alpha:1.0];   // 生成り（紙の色）
    }
}

+ (BOOL)spellCheckEnabled
{
    return [[NSUserDefaults standardUserDefaults] boolForKey:AW_KEY_SPELL_CHECK];
}

+ (BOOL)isNightPaper
{
    return [[NSUserDefaults standardUserDefaults] integerForKey:AW_KEY_PAPER_COLOR] == 3;
}

+ (NSColor *)textColor
{
    if ([AWDocument isNightPaper]) {
        return [NSColor colorWithCalibratedRed:0.905 green:0.880 blue:0.800 alpha:1.0];   // 生成りの文字
    }
    return [NSColor blackColor];
}

BOOL AWBeginThinText(void)
{
    if (![AWDocument isNightPaper]) {
        return NO;
    }
    CGContextRef context = (CGContextRef)[[NSGraphicsContext currentContext] graphicsPort];
    CGContextSaveGState(context);
    CGContextSetShouldSmoothFonts(context, false);   // ふちのぼかし（アンチエイリアス）は残る
    return YES;
}

void AWEndThinText(BOOL began)
{
    if (began) {
        CGContextRestoreGState((CGContextRef)[[NSGraphicsContext currentContext] graphicsPort]);
    }
}

// 夜の紺（紙の色と同じ）を少し暗く・明るくした色

+ (NSColor *)outlineBackgroundColor
{
    return [AWDocument isNightPaper] ? AWNavy(-0.015f) : [NSColor whiteColor];
}

+ (float)paneFontSize
{
    switch ([[NSUserDefaults standardUserDefaults] integerForKey:AW_KEY_PANE_FONT]) {
    case 1:  return 13.0;
    case 2:  return 14.0;
    case 3:  return 16.0;
    default: return 12.0;
    }
}

+ (NSColor *)paneTextColor
{
    // 見出し一覧・カードの字は本文より小さく、細く描くと薄く見えるので、本文の生成りより少し明るくする
    return [AWDocument isNightPaper] ? [NSColor colorWithCalibratedRed:0.960 green:0.945 blue:0.890 alpha:1.0]
                                     : [NSColor blackColor];
}

+ (NSColor *)cardPaneColor
{
    return [AWDocument isNightPaper] ? AWNavy(-0.030f) : [NSColor colorWithCalibratedWhite:0.91 alpha:1.0];
}

+ (NSColor *)headerColor
{
    return [AWDocument isNightPaper] ? AWNavy(-0.050f) : [NSColor colorWithCalibratedWhite:0.86 alpha:1.0];
}

+ (NSColor *)headerLineColor
{
    return [AWDocument isNightPaper] ? AWNavy(-0.085f) : [NSColor colorWithCalibratedWhite:0.62 alpha:1.0];
}

+ (NSColor *)headerTextColor
{
    return [AWDocument isNightPaper] ? [NSColor colorWithCalibratedRed:0.70 green:0.70 blue:0.66 alpha:1.0]
                                     : [NSColor colorWithCalibratedWhite:0.25 alpha:1.0];
}

// 枠の色：ふだんは落ち着いた灰色、夜は紙より少し明るい紺（欄との境目がわかるように）
+ (NSColor *)frameColor
{
    return [AWDocument isNightPaper] ? AWNavy(0.060f) : [NSColor colorWithCalibratedWhite:0.82 alpha:1.0];
}

+ (NSColor *)frameLineColor
{
    return [AWDocument isNightPaper] ? AWNavy(0.170f) : [NSColor colorWithCalibratedWhite:0.60 alpha:1.0];
}

+ (NSColor *)frameTextColor
{
    return [AWDocument isNightPaper] ? [NSColor colorWithCalibratedRed:0.78 green:0.77 blue:0.72 alpha:1.0]
                                     : [NSColor darkGrayColor];
}

+ (NSColor *)cardColorFor:(NSColor *)dayColor
{
    if (![AWDocument isNightPaper]) {
        return dayColor;
    }
    // カードの色は 2 割だけ残す（黄色いカードは黄みがかった紺に）。紙より少し明るくして、カードの形が見えるように
    return [[dayColor colorUsingColorSpaceName:NSCalibratedRGBColorSpace] blendedColorWithFraction:0.80 ofColor:AWNavy(0.045f)];
}

+ (NSColor *)selectionColor
{
    if ([AWDocument isNightPaper]) {
        return [NSColor colorWithCalibratedRed:0.250 green:0.330 blue:0.520 alpha:1.0];
    }
    return [NSColor selectedTextBackgroundColor];
}

+ (NSColor *)gridColor
{
    NSColor *line;
    switch ([[NSUserDefaults standardUserDefaults] integerForKey:AW_KEY_GRID_LINES]) {
    case 1:
        line = [NSColor colorWithCalibratedRed:0.78 green:0.55 blue:0.38 alpha:1.0];   // 薄茶（よくある原稿用紙）
        break;
    case 2:
        line = [NSColor colorWithCalibratedRed:0.40 green:0.66 blue:0.45 alpha:1.0];   // 薄緑
        break;
    default:
        return nil;
    }
    // 紙の色に 3 割だけ混ぜて、ごく薄くする（夜の紺の地では、少し控えめに 2 割）
    return [[[AWDocument paperColor] colorUsingColorSpaceName:NSCalibratedRGBColorSpace]
               blendedColorWithFraction:([AWDocument isNightPaper] ? 0.20 : 0.30) ofColor:line];
}

+ (NSSize)textInset
{
    switch ([[NSUserDefaults standardUserDefaults] integerForKey:AW_KEY_TEXT_MARGIN]) {
    case 0:
        return NSMakeSize(14.0, 14.0);   // 狭い
    case 2:
        return NSMakeSize(72.0, 40.0);   // 広い
    default:
        return NSMakeSize(40.0, 28.0);   // ふつう
    }
}

+ (void)appearanceDidChange
{
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];   // 型をはっきり書く
    [center postNotificationName:AWAppearanceDidChangeNotification object:nil];
}

+ (NSDictionary *)defaultTextAttributes
{
    if (sTextAttributes == nil) {
        NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
        float size = [ud floatForKey:AW_KEY_FONT_SIZE];
        if (size < 6.0) {
            size = 14.0;
        }
        NSFont *font = [NSFont fontWithName:[ud stringForKey:AW_KEY_FONT_NAME] size:size];
        if (font == nil) {
            font = [NSFont fontWithName:@"HiraMinPro-W3" size:size];   // 設定のフォントが無いとき
        }
        if (font == nil) {
            // 新しい macOS（El Capitan 以降）はヒラギノ明朝 ProN だけのことがある
            font = [NSFont fontWithName:@"HiraMinProN-W3" size:size];
        }
        if (font == nil) {
            font = [NSFont systemFontOfSize:size];
        }
        NSMutableParagraphStyle *style = [[NSMutableParagraphStyle alloc] init];
        [style setLineSpacing:[ud floatForKey:AW_KEY_LINE_SPACING]];
        NSMutableDictionary *attributes = [NSMutableDictionary dictionaryWithObjectsAndKeys:
                                              font, NSFontAttributeName,
                                              style, NSParagraphStyleAttributeName,
                                              [AWDocument textColor], NSForegroundColorAttributeName,
                                              nil];
        // 字間：1 字ごとに右へあけるすき間（NSKernAttributeName。0 なら付けない）
        float letterSpacing = [ud floatForKey:AW_KEY_LETTER_SPACING];
        if (letterSpacing > 0.0) {
            [attributes setObject:[NSNumber numberWithFloat:letterSpacing] forKey:NSKernAttributeName];
        }
        sTextAttributes = [attributes copy];
        [style release];
    }
    return sTextAttributes;
}

+ (void)textAttributesDidChange
{
    [sTextAttributes release];
    sTextAttributes = nil;
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center postNotificationName:AWTextAttributesDidChangeNotification object:nil];
}

- (id)init
{
    self = [super init];
    if (self != nil) {
        textStorage = [[NSTextStorage alloc] init];
        cardStore = [[AWCardStore alloc] init];
        NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
        [center addObserver:self
                   selector:@selector(textStorageDidProcessEditing:)
                       name:NSTextStorageDidProcessEditingNotification
                     object:textStorage];

        int interval = [[NSUserDefaults standardUserDefaults] integerForKey:AW_KEY_BACKUP_INTERVAL];
        if (interval < 30) {
            interval = 30;
        }
        // タイマーは書類を retain するので、close で必ず止める
        backupTimer = [[NSTimer scheduledTimerWithTimeInterval:interval
                                                        target:self
                                                      selector:@selector(backupTimerFired:)
                                                      userInfo:nil
                                                       repeats:YES] retain];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [backupTimer invalidate];
    [backupTimer release];
    [textStorage release];
    [cardStore release];
    [super dealloc];
}

- (void)close
{
    [backupTimer invalidate];
    [backupTimer release];
    backupTimer = nil;
    [super close];
}

// ウインドウの題名。日記のファイルなら「日記　2026年11月」のように出す
- (NSString *)displayName
{
    NSString *path = [[self fileURL] path];
    if ([AWDiary isDiaryFile:path]) {
        return [NSString stringWithFormat:AWStr("日記　%@"), [AWDiary titleOfFile:path]];
    }
    return [super displayName];
}

- (NSTextStorage *)textStorage
{
    return textStorage;
}

- (void)makeWindowControllers
{
    AWWindowController *controller = [[AWWindowController alloc] init];
    [self addWindowController:controller];
    [controller release];
}

// ウインドウが表示されたあとに呼ばれる。速度の記録と Shift_JIS の知らせをここで行う
- (void)showWindows
{
    [super showWindows];

    if (openStartTime > 0) {
        NSLog(@"[AW] open: %.3f sec (%u chars)",
              AWNow() - openStartTime, (unsigned int)[textStorage length]);
        openStartTime = 0;
    }

    if (openedAsShiftJIS) {
        openedAsShiftJIS = NO;
        NSWindowController *controller = [[self windowControllers] objectAtIndex:0];
        NSWindow *window = [controller window];
        NSBeginAlertSheet(AWStr("Shift_JIS のファイルとして開きました"),
                          @"OK", nil, nil, window, nil, NULL, NULL, NULL,
                          @"%@", AWStr("保存すると、文字コードが UTF-8 に変わります。"));
    }

    if (cardsLoadFailed) {
        cardsLoadFailed = NO;
        NSWindowController *controller = [[self windowControllers] objectAtIndex:0];
        NSBeginAlertSheet(AWStr("カードのファイルを読めませんでした"),
                          @"OK", nil, nil, [controller window], nil, NULL, NULL, NULL,
                          @"%@", AWStr("ファイルを守るため、この原稿のカードの変更は保存しません。"
                                       "（.cards ファイルが壊れているか、新しい版の LightWriter で作られています）"));
    }
}

#pragma mark カード

- (AWCardStore *)cardStore
{
    return cardStore;
}

// 原稿の置き場所から、カードのファイルの置き場所を作る（例：原稿.txt → 原稿.txt.cards）
- (NSString *)cardsPathForURL:(NSURL *)url
{
    return [[url path] stringByAppendingString:@".cards"];
}

- (void)writeCardsForURL:(NSURL *)url
{
    NSString *path = [self cardsPathForURL:url];
    // カードも目標字数も見出しの短い名前も無く、ファイルも無いなら、空のファイルは作らない
    if ([cardStore count] == 0 && [cardStore targetType] == 0 && [[cardStore headingNames] count] == 0
        && ![[NSFileManager defaultManager] fileExistsAtPath:path]) {
        return;
    }
    [cardStore writeToFile:path];
}

- (void)cardsDidChange
{
    NSURL *url = [self fileURL];
    if (url != nil) {
        [self writeCardsForURL:url];
    }
}

// 原稿を開くとき（「保存した状態に戻す」も含む）：本文を読んだあとカードも読む
- (BOOL)readFromURL:(NSURL *)absoluteURL ofType:(NSString *)typeName error:(NSError **)outError
{
    if (![super readFromURL:absoluteURL ofType:typeName error:outError]) {
        return NO;
    }
    AWCardStore *store = [[AWCardStore alloc] init];
    if (![store loadFromFile:[self cardsPathForURL:absoluteURL]]) {
        cardsLoadFailed = YES;
    }
    [cardStore release];
    cardStore = store;

    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center postNotificationName:AWCardsDidReloadNotification object:self];
    return YES;
}

// 原稿を保存するとき：本文を保存したあと、カードも保存先の横に保存する
// （「別名で保存」でも新しい名前の .cards ができる）
- (BOOL)saveToURL:(NSURL *)absoluteURL ofType:(NSString *)typeName
 forSaveOperation:(NSSaveOperationType)saveOperation error:(NSError **)outError
{
    BOOL ok = [super saveToURL:absoluteURL ofType:typeName forSaveOperation:saveOperation error:outError];
    if (ok && saveOperation != NSAutosaveOperation) {
        // 打ってすぐ保存したとき、カードと短い名前が古い見出しのまま保存されないようにする
        NSArray *controllers = [self windowControllers];
        unsigned int i;
        for (i = 0; i < [controllers count]; i++) {
            id controller = [controllers objectAtIndex:i];
            if ([controller respondsToSelector:@selector(flushHeadings)]) {
                [controller flushHeadings];
            }
        }
        [self writeCardsForURL:absoluteURL];
    }
    return ok;
}

#pragma mark 読み込み

// 文字のデータを文字列に変える。UTF-8 で読めなければ Shift_JIS で読み直す
- (NSString *)decodeData:(NSData *)data
{
    NSString *string = [[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] autorelease];
    if (string != nil) {
        return string;
    }

    // Windows 系の Shift_JIS（CP932）を先に試す。機種依存文字（①など）も読めるため
    NSStringEncoding cp932 = CFStringConvertEncodingToNSStringEncoding(kCFStringEncodingDOSJapanese);
    string = [[[NSString alloc] initWithData:data encoding:cp932] autorelease];
    if (string == nil) {
        string = [[[NSString alloc] initWithData:data encoding:NSShiftJISStringEncoding] autorelease];
    }
    if (string != nil) {
        openedAsShiftJIS = YES;
    }
    return string;
}

- (BOOL)readFromData:(NSData *)data ofType:(NSString *)typeName error:(NSError **)outError
{
    openStartTime = AWNow();
    openedAsShiftJIS = NO;

    NSString *decoded = [self decodeData:data];
    if (decoded == nil) {
        if (outError != NULL) {
            NSDictionary *info = [NSDictionary dictionaryWithObject:
                                     AWStr("UTF-8 でも Shift_JIS でも読めないファイルです。")
                                                             forKey:NSLocalizedDescriptionKey];
            *outError = [NSError errorWithDomain:NSCocoaErrorDomain
                                            code:NSFileReadInapplicableStringEncodingError
                                        userInfo:info];
        }
        return NO;
    }

    NSMutableString *string = [[decoded mutableCopy] autorelease];

    // 先頭の BOM（UTF-8 の目印の見えない文字）を取り除く
    if ([string length] > 0 && [string characterAtIndex:0] == 0xFEFF) {
        [string deleteCharactersInRange:NSMakeRange(0, 1)];
    }

    // 改行を LF にそろえる（CRLF → LF、CR → LF）
    if ([string rangeOfString:@"\r"].location != NSNotFound) {
        [string replaceOccurrencesOfString:@"\r\n" withString:@"\n"
                                   options:0 range:NSMakeRange(0, [string length])];
        [string replaceOccurrencesOfString:@"\r" withString:@"\n"
                                   options:0 range:NSMakeRange(0, [string length])];
    }

    [textStorage beginEditing];
    [textStorage replaceCharactersInRange:NSMakeRange(0, [textStorage length]) withString:string];
    [textStorage setAttributes:[AWDocument defaultTextAttributes]
                         range:NSMakeRange(0, [textStorage length])];
    [textStorage endEditing];
    changedSinceBackup = NO;   // 開いた直後はバックアップ不要

    NSLog(@"[AW] read+decode: %.3f sec", AWNow() - openStartTime);
    return YES;
}

#pragma mark 保存

- (NSData *)dataOfType:(NSString *)typeName error:(NSError **)outError
{
    // 常に UTF-8、改行 LF で保存する
    return [[textStorage string] dataUsingEncoding:NSUTF8StringEncoding];
}

#pragma mark 自動バックアップ

// 本文の文字が変わったら印をつける（フォントの変更など、書式だけの変更は数えない）
- (void)textStorageDidProcessEditing:(NSNotification *)notification
{
    if ([textStorage editedMask] & NSTextStorageEditedCharacters) {
        changedSinceBackup = YES;
    }
}

// 数分ごとに呼ばれる。前回から本文が変わっていれば、日付つきのコピーを残す（5 世代。AWBackup）
- (void)backupTimerFired:(NSTimer *)timer
{
    if (!changedSinceBackup) {
        return;   // 変わっていない
    }
    NSString *path = [[self fileURL] path];
    if (path == nil) {
        return;   // まだ一度も保存していない書類は、名前が決まっていないので残さない
    }
    if ([AWDiary isDiaryFile:path]) {
        // 日記はフォルダごと残す
        [AWBackup backupDiaryFolder:[AWDiary folder] dayPath:path text:[textStorage string]];
    } else {
        [AWBackup backupDocumentAtPath:path text:[textStorage string]
                             cardsPath:[self cardsPathForURL:[self fileURL]]];
    }
    changedSinceBackup = NO;
}

@end
