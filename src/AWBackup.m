// AWBackup.m

#import "AWBackup.h"
#import "AWCommon.h"

@implementation AWBackup

// バックアップのテキストには先頭に UTF-8 の目印（BOM）を付ける。
// Tiger のテキストエディットなどでダブルクリックしても、文字化けせずに開けるように。
// （本文の .txt には付けない。LightWriter で開くときは目印を読み飛ばす）
static NSData *AWDataWithBOM(NSData *data)
{
    static const unsigned char bom[3] = { 0xEF, 0xBB, 0xBF };
    if ([data length] >= 3 && memcmp([data bytes], bom, 3) == 0) {
        return data;   // もう付いている
    }
    NSMutableData *result = [NSMutableData dataWithBytes:bom length:3];
    [result appendData:data];
    return result;
}

// フォルダ src の中身を dest にコピーする。.txt には BOM を付け、ほかのファイルはそのままコピーする
+ (void)copyFolder:(NSString *)src toFolder:(NSString *)dest
{
    NSFileManager *manager = [NSFileManager defaultManager];
    [manager createDirectoryAtPath:dest attributes:nil];
    NSArray *names = [manager directoryContentsAtPath:src];
    unsigned int i;
    for (i = 0; i < [names count]; i++) {
        NSString *name = [names objectAtIndex:i];
        NSString *from = [src stringByAppendingPathComponent:name];
        NSString *to = [dest stringByAppendingPathComponent:name];
        if ([[name pathExtension] isEqualToString:@"txt"]) {
            NSData *data = [NSData dataWithContentsOfFile:from];
            if (data != nil) {
                [AWDataWithBOM(data) writeToFile:to atomically:NO];
            }
        } else {
            [manager copyPath:from toPath:to handler:nil];
        }
    }
}

+ (NSString *)folder
{
    NSString *folder = [[NSUserDefaults standardUserDefaults] stringForKey:AW_KEY_BACKUP_FOLDER];
    if ([folder length] > 0) {
        return [folder stringByStandardizingPath];
    }
    return [[NSHomeDirectory() stringByAppendingPathComponent:@"Documents"]
               stringByAppendingPathComponent:AWStr("LightWriter バックアップ")];
}

+ (NSString *)extraFolder
{
    NSString *folder = [[NSUserDefaults standardUserDefaults] stringForKey:AW_KEY_BACKUP_EXTRA_FOLDER];
    if ([folder length] == 0) {
        return nil;
    }
    return [folder stringByStandardizingPath];
}

// 保存先の一覧（もう 1 か所は、USB メモリが外れているなど、今そこに無ければ使わない）
+ (NSArray *)roots
{
    NSMutableArray *roots = [NSMutableArray arrayWithObject:[self folder]];
    NSString *extra = [self extraFolder];
    BOOL isFolder = NO;
    if (extra != nil) {
        if ([[NSFileManager defaultManager] fileExistsAtPath:extra isDirectory:&isFolder] && isFolder) {
            [roots addObject:extra];
        } else {
            NSLog(@"[AW] backup: extra folder not available: %@", extra);
        }
    }
    return roots;
}

// 日時の文字（例：2026-11-30_211500）。名前の順に並べると古い順になる形
+ (NSString *)stamp
{
    return [[NSCalendarDate calendarDate] descriptionWithCalendarFormat:@"%Y-%m-%d_%H%M%S"];
}

// フォルダが無ければ作る（途中のフォルダも）。作れなければ NO
+ (BOOL)makeFolder:(NSString *)path
{
    NSFileManager *manager = [NSFileManager defaultManager];
    BOOL isFolder = NO;
    if ([manager fileExistsAtPath:path isDirectory:&isFolder]) {
        return isFolder;
    }
    if (![self makeFolder:[path stringByDeletingLastPathComponent]]) {
        return NO;
    }
    return [manager createDirectoryAtPath:path attributes:nil];
}

// folder の中で「prefix 日時suffix」の形のものを古い順に並べ、新しい keep 個を残して消す
+ (void)pruneFolder:(NSString *)folder prefix:(NSString *)prefix suffix:(NSString *)suffix keep:(unsigned int)keep
{
    NSFileManager *manager = [NSFileManager defaultManager];
    NSArray *names = [[manager directoryContentsAtPath:folder] sortedArrayUsingSelector:@selector(compare:)];
    NSMutableArray *ours = [NSMutableArray array];
    unsigned int i;
    for (i = 0; i < [names count]; i++) {
        NSString *name = [names objectAtIndex:i];
        // 「prefix」＋ 日時 17 文字 ＋「suffix」の形だけを対象にする（ほかのファイルは消さない）
        if ([name hasPrefix:prefix] && [name hasSuffix:suffix]
            && [name length] == [prefix length] + 17 + [suffix length]) {
            [ours addObject:name];
        }
    }
    while ([ours count] > keep) {
        NSString *oldest = [ours objectAtIndex:0];
        [manager removeFileAtPath:[folder stringByAppendingPathComponent:oldest] handler:nil];
        if ([suffix isEqualToString:@".txt"]) {
            // 一緒にコピーしたカードも消す
            NSString *cards = [[folder stringByAppendingPathComponent:oldest] stringByAppendingString:@".cards"];
            if ([manager fileExistsAtPath:cards]) {
                [manager removeFileAtPath:cards handler:nil];
            }
        }
        [ours removeObjectAtIndex:0];
    }
}

+ (void)backupDocumentAtPath:(NSString *)path text:(NSString *)text cardsPath:(NSString *)cardsPath
{
    NSTimeInterval start = AWNow();
    NSFileManager *manager = [NSFileManager defaultManager];
    NSString *name = [path lastPathComponent];                                       // 原稿.txt
    NSString *base = [name stringByDeletingPathExtension];                           // 原稿
    NSString *parent = [[path stringByDeletingLastPathComponent] lastPathComponent]; // 書類
    // 同じ名前の原稿がほかのフォルダにあっても混ざらないように、入っているフォルダの名前もつける
    NSString *folderName = [NSString stringWithFormat:AWStr("%@（%@）"), name, parent];
    NSString *prefix = [base stringByAppendingString:@" "];
    NSString *fileName = [NSString stringWithFormat:@"%@%@.txt", prefix, [self stamp]];
    NSData *data = AWDataWithBOM([text dataUsingEncoding:NSUTF8StringEncoding]);

    NSArray *roots = [self roots];
    unsigned int i;
    for (i = 0; i < [roots count]; i++) {
        NSString *folder = [[roots objectAtIndex:i] stringByAppendingPathComponent:folderName];
        if (![self makeFolder:folder]) {
            NSLog(@"[AW] backup failed (folder): %@", folder);
            continue;
        }
        NSString *dest = [folder stringByAppendingPathComponent:fileName];
        if (![data writeToFile:dest atomically:YES]) {
            NSLog(@"[AW] backup failed: %@", dest);
            continue;
        }
        if (cardsPath != nil && [manager fileExistsAtPath:cardsPath]) {
            [manager copyPath:cardsPath toPath:[dest stringByAppendingString:@".cards"] handler:nil];
        }
        [self pruneFolder:folder prefix:prefix suffix:@".txt" keep:AW_BACKUP_GENERATIONS];
    }
    NSLog(@"[AW] backup: %.3f sec (%@)", AWNow() - start, fileName);
}

+ (void)backupDiaryFolder:(NSString *)diaryFolder dayPath:(NSString *)dayPath text:(NSString *)text
{
    NSTimeInterval start = AWNow();
    NSFileManager *manager = [NSFileManager defaultManager];
    NSString *diaryName = [diaryFolder lastPathComponent];
    NSString *monthName = [[dayPath stringByDeletingLastPathComponent] lastPathComponent];   // 2026-11
    NSString *year = [monthName substringToIndex:4];                                          // 2026
    NSString *folderName = [NSString stringWithFormat:AWStr("日記（%@）"), diaryName];
    NSString *prefix = [diaryName stringByAppendingString:@" "];
    NSString *copyName = [NSString stringWithFormat:@"%@%@", prefix, [self stamp]];
    NSData *data = AWDataWithBOM([text dataUsingEncoding:NSUTF8StringEncoding]);

    // 書いている年の月のフォルダだけをコピーする（過去の年は書き換えないので、その年のバックアップが残っている）
    NSArray *names = [manager directoryContentsAtPath:diaryFolder];
    NSMutableArray *months = [NSMutableArray array];
    unsigned int i, j;
    for (i = 0; i < [names count]; i++) {
        NSString *name = [names objectAtIndex:i];
        if ([name length] == 7 && [name hasPrefix:[year stringByAppendingString:@"-"]]) {
            [months addObject:name];
        }
    }

    NSArray *roots = [self roots];
    for (i = 0; i < [roots count]; i++) {
        // 保存先が日記フォルダの中にあると、コピーがコピーを含んでどんどん大きくなるので使わない
        NSString *root = [roots objectAtIndex:i];
        if ([[root stringByAppendingString:@"/"] hasPrefix:[diaryFolder stringByAppendingString:@"/"]]) {
            NSLog(@"[AW] diary backup skipped (inside diary folder): %@", root);
            continue;
        }
        // バックアップ/日記（日記フォルダ名）/2026/日記フォルダ名 2026-11-30_211500/2026-11/…
        NSString *folder = [[root stringByAppendingPathComponent:folderName] stringByAppendingPathComponent:year];
        NSString *dest = [folder stringByAppendingPathComponent:copyName];
        if (![self makeFolder:dest]) {
            NSLog(@"[AW] diary backup failed (folder): %@", dest);
            continue;
        }
        for (j = 0; j < [months count]; j++) {
            NSString *month = [months objectAtIndex:j];
            [self copyFolder:[diaryFolder stringByAppendingPathComponent:month]
                    toFolder:[dest stringByAppendingPathComponent:month]];
        }
        // 今書いている日は、まだ保存していない分も含めて書き込む
        NSString *dayDest = [[dest stringByAppendingPathComponent:monthName]
                                stringByAppendingPathComponent:[dayPath lastPathComponent]];
        [self makeFolder:[dayDest stringByDeletingLastPathComponent]];
        if (![data writeToFile:dayDest atomically:YES]) {
            NSLog(@"[AW] diary backup failed: %@", dayDest);
        }
        [self pruneFolder:folder prefix:prefix suffix:@"" keep:AW_BACKUP_GENERATIONS];
    }
    NSLog(@"[AW] diary backup: %.3f sec (%@, %u months)", AWNow() - start, copyName, (unsigned int)[months count]);
}

@end
