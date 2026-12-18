// AWDiary.m

#import "AWDiary.h"
#import "AWHeading.h"
#import "AWOutlineParser.h"
#import "AWWindowController.h"
#import "AWCommon.h"

#define AW_KEY_DIARY_FOLDER @"AWDiaryFolder"
#define AW_LABEL_READ_BYTES 300   // 一覧の文字を作るために、ファイルの頭から読む量

// 一度読んだ日のファイルの一覧用の文字（ファイルの場所 → { date = 更新日時; label = 「30日（月） 晴れ」 }）
static NSMutableDictionary *AWDiaryLabelCache = nil;

@implementation AWDiary

+ (NSString *)folder
{
    NSString *folder = [[NSUserDefaults standardUserDefaults] stringForKey:AW_KEY_DIARY_FOLDER];
    if ([folder length] == 0) {
        return nil;
    }
    return [folder stringByStandardizingPath];
}

+ (BOOL)chooseFolder
{
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    [panel setCanChooseFiles:NO];
    [panel setCanChooseDirectories:YES];
    [panel setCanCreateDirectories:YES];
    [panel setAllowsMultipleSelection:NO];
    [panel setTitle:AWStr("日記のフォルダ")];
    [panel setPrompt:AWStr("このフォルダにする")];
    [panel setMessage:AWStr("日記を入れるフォルダを選んでください。新しく作るときは「新規フォルダ」を押してください。")];
    if ([panel runModalForDirectory:[self folder] file:nil types:nil] != NSOKButton) {
        return NO;
    }
    NSString *folder = [[panel filenames] objectAtIndex:0];
    [[NSUserDefaults standardUserDefaults] setObject:folder forKey:AW_KEY_DIARY_FOLDER];
    [[NSUserDefaults standardUserDefaults] synchronize];
    return YES;
}

#pragma mark 名前の決まり

// name の先頭 length 文字が「数字と - 」の決まった並びなら YES（dashes は - が来る位置の一覧）
static BOOL AWMatchesDigits(NSString *name, unsigned int length, unsigned int dash1, unsigned int dash2)
{
    if ([name length] < length) {
        return NO;
    }
    unsigned int i;
    for (i = 0; i < length; i++) {
        unichar c = [name characterAtIndex:i];
        if (i == dash1 || i == dash2) {
            if (c != '-') {
                return NO;
            }
        } else if (c < '0' || c > '9') {
            return NO;
        }
    }
    return YES;
}

// 「2026-11」の形のフォルダ名なら YES
static BOOL AWIsMonthFolderName(NSString *name)
{
    return [name length] == 7 && AWMatchesDigits(name, 7, 4, 99);
}

// 「2026-11-30.txt」の形のファイル名なら YES
static BOOL AWIsDayFileName(NSString *name)
{
    return [name length] == 14 && [name hasSuffix:@".txt"] && AWMatchesDigits(name, 10, 4, 7);
}

+ (BOOL)isDiaryFile:(NSString *)path
{
    NSString *folder = [self folder];
    if (folder == nil || path == nil) {
        return NO;
    }
    path = [path stringByStandardizingPath];
    NSString *name = [path lastPathComponent];
    NSString *monthFolder = [path stringByDeletingLastPathComponent];
    NSString *monthName = [monthFolder lastPathComponent];
    return AWIsDayFileName(name)
        && AWIsMonthFolderName(monthName)
        && [name hasPrefix:monthName]
        && [[monthFolder stringByDeletingLastPathComponent] isEqualToString:folder];
}

// ファイル名から日付を作る（2026-11-30.txt → 2026年11月30日）
static NSCalendarDate *AWDateOfFile(NSString *path)
{
    NSString *name = [path lastPathComponent];
    return [NSCalendarDate dateWithYear:[[name substringToIndex:4] intValue]
                                  month:[[name substringWithRange:NSMakeRange(5, 2)] intValue]
                                    day:[[name substringWithRange:NSMakeRange(8, 2)] intValue]
                                   hour:12 minute:0 second:0
                               timeZone:nil];
}

static NSString *AWWeekdayName(NSCalendarDate *date)
{
    static const char *weekdays[] = { "日", "月", "火", "水", "木", "金", "土" };
    return AWStr(weekdays[[date dayOfWeek] % 7]);   // 0 が日曜日
}

+ (NSString *)titleOfFile:(NSString *)path
{
    NSCalendarDate *date = AWDateOfFile(path);
    return [NSString stringWithFormat:AWStr("%d年%d月%d日（%@）"),
               [date yearOfCommonEra], [date monthOfYear], [date dayOfMonth], AWWeekdayName(date)];
}

+ (NSString *)monthTitleOfFile:(NSString *)path
{
    NSCalendarDate *date = AWDateOfFile(path);
    return [NSString stringWithFormat:AWStr("%d年%d月"), [date yearOfCommonEra], [date monthOfYear]];
}

+ (NSString *)yearTitleOfFile:(NSString *)path
{
    return [NSString stringWithFormat:AWStr("%d年"), [AWDateOfFile(path) yearOfCommonEra]];
}

+ (NSString *)shortMonthTitleOfFile:(NSString *)path
{
    if (!AWIsJapanese()) {
        return [AWDateOfFile(path) descriptionWithCalendarFormat:@"%B"];   // 英語の月の名前（November など）
    }
    return [NSString stringWithFormat:AWStr("%d月"), [AWDateOfFile(path) monthOfYear]];
}

// 日の場所（日記フォルダ/2026-11/2026-11-30.txt）
+ (NSString *)dayFileForDate:(NSCalendarDate *)date
{
    NSString *month = [NSString stringWithFormat:@"%04d-%02d", (int)[date yearOfCommonEra], (int)[date monthOfYear]];
    NSString *name = [NSString stringWithFormat:@"%@-%02d.txt", month, (int)[date dayOfMonth]];
    return [[[self folder] stringByAppendingPathComponent:month] stringByAppendingPathComponent:name];
}

#pragma mark 目次（見出し一覧）

// 一覧に出す日の文字。1 行目の見出しから「2026年11月」を取ったもの（例：「30日（月） 晴れ」）
+ (NSString *)labelOfDayFile:(NSString *)path
{
    if (AWDiaryLabelCache == nil) {
        AWDiaryLabelCache = [[NSMutableDictionary alloc] init];
    }
    NSDictionary *attributes = [[NSFileManager defaultManager] fileAttributesAtPath:path traverseLink:YES];
    NSDate *modified = [attributes fileModificationDate];
    NSDictionary *cached = [AWDiaryLabelCache objectForKey:path];
    if (cached != nil && modified != nil && [[cached objectForKey:@"date"] isEqualToDate:modified]) {
        return [cached objectForKey:@"label"];
    }

    // 頭の数百バイトだけ読む（1 行目だけあればよい）
    NSString *label = nil;
    NSFileHandle *handle = [NSFileHandle fileHandleForReadingAtPath:path];
    NSData *data = [handle readDataOfLength:AW_LABEL_READ_BYTES];
    [handle closeFile];
    NSString *head = nil;
    if (data != nil) {
        // 途中で文字が切れて UTF-8 として読めないときは、1 バイトずつ短くして読み直す
        unsigned int length = [data length];
        while (head == nil && length > 0 && [data length] - length < 4) {
            head = [[[NSString alloc] initWithData:[data subdataWithRange:NSMakeRange(0, length)]
                                          encoding:NSUTF8StringEncoding] autorelease];
            length--;
        }
    }
    if (head != nil) {
        NSUInteger lineStart, lineEnd, contentsEnd;   // getLineStart: に渡すので NSUInteger（64bit 対応）
        unsigned int titleStart;   // 自前の関数が unsigned int * で受け取る
        [head getLineStart:&lineStart end:&lineEnd contentsEnd:&contentsEnd forRange:NSMakeRange(0, 0)];
        if ([AWOutlineParser headingLevelInString:head lineStart:0 contentsEnd:contentsEnd titleStart:&titleStart] > 0) {
            label = [head substringWithRange:NSMakeRange(titleStart, contentsEnd - titleStart)];
            NSString *month = [self monthTitleOfFile:path];
            if ([label hasPrefix:month]) {
                label = [label substringFromIndex:[month length]];
            }
        }
    }
    if ([label length] == 0) {
        NSCalendarDate *date = AWDateOfFile(path);
        label = [NSString stringWithFormat:AWStr("%d日（%@）"), [date dayOfMonth], AWWeekdayName(date)];
    }
    if (modified != nil) {
        [AWDiaryLabelCache setObject:[NSDictionary dictionaryWithObjectsAndKeys:modified, @"date", label, @"label", nil]
                              forKey:path];
    }
    return label;
}

+ (NSArray *)diaryHeadings
{
    NSMutableArray *result = [NSMutableArray array];
    NSString *folder = [self folder];
    if (folder == nil) {
        return result;
    }
    NSFileManager *manager = [NSFileManager defaultManager];
    NSArray *months = [[manager directoryContentsAtPath:folder] sortedArrayUsingSelector:@selector(compare:)];
    NSString *lastYear = nil;
    unsigned int i, j;

    for (i = 0; i < [months count]; i++) {
        NSString *monthName = [months objectAtIndex:i];
        if (!AWIsMonthFolderName(monthName)) {
            continue;
        }
        NSString *monthFolder = [folder stringByAppendingPathComponent:monthName];
        NSArray *days = [[manager directoryContentsAtPath:monthFolder] sortedArrayUsingSelector:@selector(compare:)];
        NSMutableArray *dayHeadings = [NSMutableArray array];
        for (j = 0; j < [days count]; j++) {
            NSString *dayName = [days objectAtIndex:j];
            if (!AWIsDayFileName(dayName) || ![dayName hasPrefix:monthName]) {
                continue;
            }
            NSString *path = [monthFolder stringByAppendingPathComponent:dayName];
            AWHeading *day = [[AWHeading alloc] initWithLevel:3 title:[self labelOfDayFile:path] location:0];
            [day setFilePath:path];
            [dayHeadings addObject:day];
            [day release];
        }
        if ([dayHeadings count] == 0) {
            continue;   // 日のファイルが無い月は出さない
        }
        // 年が変わったら年の見出し（第 1 階層）を入れる
        NSString *dayPath = [[dayHeadings objectAtIndex:0] filePath];
        NSString *yearTitle = [self yearTitleOfFile:dayPath];
        if (![yearTitle isEqualToString:lastYear]) {
            AWHeading *year = [[AWHeading alloc] initWithLevel:1 title:yearTitle location:0];
            [year setFilePath:@""];   // 年と月の見出しはどのファイルでもない（クリックしても切り替えない）
            [result addObject:year];
            [year release];
            lastYear = yearTitle;
        }
        AWHeading *month = [[AWHeading alloc] initWithLevel:2 title:[self shortMonthTitleOfFile:dayPath] location:0];
        [month setFilePath:@""];
        [result addObject:month];
        [month release];
        [result addObjectsFromArray:dayHeadings];
    }
    return result;
}

#pragma mark 今日のページ

// 天気を聞く。選んだ天気（「書かない」なら空の文字列）を返す
+ (NSString *)askWeatherForDate:(NSCalendarDate *)date
{
    NSString *title = [NSString stringWithFormat:AWStr("%d月%d日（%@）"),
                          [date monthOfYear], [date dayOfMonth], AWWeekdayName(date)];
    NSAlert *alert = [[[NSAlert alloc] init] autorelease];
    [alert setMessageText:AWStr("今日の天気は？")];
    [alert setInformativeText:[NSString stringWithFormat:AWStr("%@ の日記を始めます。"), title]];
    NSArray *weathers = [NSArray arrayWithObjects:AWStr("晴れ"), AWStr("曇り"), AWStr("雨"), AWStr("雪"), nil];
    unsigned int i;
    for (i = 0; i < [weathers count]; i++) {
        [alert addButtonWithTitle:[weathers objectAtIndex:i]];
    }
    NSButton *none = [alert addButtonWithTitle:AWStr("書かない")];
    [none setKeyEquivalent:@"\033"];   // esc キーでも「書かない」

    int index = [alert runModal] - NSAlertFirstButtonReturn;
    if (index >= 0 && index < (int)[weathers count]) {
        return [weathers objectAtIndex:index];
    }
    return @"";
}

// 今日のページを作る（1 行目に日付と天気の見出し、その下に空行）。作れなければ nil
+ (NSString *)createDayFileForDate:(NSCalendarDate *)date weather:(NSString *)weather
{
    NSString *path = [self dayFileForDate:date];
    NSString *monthFolder = [path stringByDeletingLastPathComponent];
    NSFileManager *manager = [NSFileManager defaultManager];
    BOOL isFolder = NO;
    if (![manager fileExistsAtPath:monthFolder isDirectory:&isFolder]) {
        if (![manager createDirectoryAtPath:monthFolder attributes:nil]) {
            return nil;
        }
    } else if (!isFolder) {
        return nil;
    }
    NSString *heading = [NSString stringWithFormat:AWStr("# %d年%d月%d日（%@）"),
                            [date yearOfCommonEra], [date monthOfYear], [date dayOfMonth], AWWeekdayName(date)];
    if ([weather length] > 0) {
        heading = [NSString stringWithFormat:@"%@ %@", heading, weather];
    }
    NSString *text = [heading stringByAppendingString:@"\n\n"];
    if (![[text dataUsingEncoding:NSUTF8StringEncoding] writeToFile:path atomically:YES]) {
        return nil;
    }
    return path;
}

+ (void)openDiary
{
    [self openDiaryWithFrame:nil];
}

+ (NSDocument *)openDiaryWithFrame:(NSValue *)frame
{
    NSFileManager *manager = [NSFileManager defaultManager];
    if ([self folder] == nil || ![manager fileExistsAtPath:[self folder]]) {
        if (![self chooseFolder]) {
            return nil;
        }
    }

    // 今日のページ。まだなければ天気を聞いて作る
    NSCalendarDate *today = [NSCalendarDate calendarDate];
    NSString *path = [self dayFileForDate:today];
    if (![manager fileExistsAtPath:path]) {
        NSString *weather = [self askWeatherForDate:today];
        path = [self createDayFileForDate:today weather:weather];
        if (path == nil) {
            NSRunAlertPanel(AWStr("今日の日記のファイルを作れませんでした"),
                            @"%@", @"OK", nil, nil,
                            AWStr("日記のフォルダに書き込めるか確かめてください。"));
            return nil;
        }
    }

    // 日記のウインドウがもう開いていれば、そのウインドウで今日のページに切り替える
    NSDocumentController *controller = [NSDocumentController sharedDocumentController];
    NSArray *documents = [controller documents];
    unsigned int i;
    for (i = 0; i < [documents count]; i++) {
        NSDocument *document = [documents objectAtIndex:i];
        if ([self isDiaryFile:[[document fileURL] path]] && [[document windowControllers] count] > 0) {
            AWWindowController *windowController = [[document windowControllers] lastObject];
            if (frame != nil) {
                [[windowController window] setFrame:[frame rectValue] display:NO];
            }
            [windowController showWindow:self];
            [windowController showDiaryFile:path];
            return document;
        }
    }

    // 新しく開く。ウインドウの場所を決めてから出す
    NSError *error = nil;
    NSDocument *document = [controller openDocumentWithContentsOfURL:[NSURL fileURLWithPath:path] display:NO error:&error];
    if (document == nil) {
        if (error != nil) {
            [controller presentError:error];
        }
        return nil;
    }
    if ([[document windowControllers] count] == 0) {
        [document makeWindowControllers];
    }
    if (frame != nil) {
        NSWindowController *windowController = [[document windowControllers] lastObject];   // 型をはっきり書く
        [[windowController window] setFrame:[frame rectValue] display:NO];
    }
    [document showWindows];
    return document;
}

@end
