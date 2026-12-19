// AWCardStore.m

#import "AWCardStore.h"
#import "AWCard.h"

// このアプリが書くファイル形式の版。
//   1 … 見出しごとのカード（試作。type 項目あり）
//   2 … 原稿全体の付箋。本文への結びつき（offset 項目）を追加
// 版 1 のファイルもそのまま読める（type は無視する）。
#define AW_CARDS_VERSION 2

@implementation AWCardStore

- (id)init
{
    self = [super init];
    if (self != nil) {
        cards = [[NSMutableArray alloc] init];
    }
    return self;
}

- (void)dealloc
{
    [cards release];
    [headingNames release];
    [super dealloc];
}

- (BOOL)loadFromFile:(NSString *)path
{
    [cards removeAllObjects];
    loadFailed = NO;
    targetType = 0;
    targetCount = 0;
    [self setHeadingNames:nil];

    if (![[NSFileManager defaultManager] fileExistsAtPath:path]) {
        return YES;   // カードのファイルがまだ無いだけ
    }

    NSDictionary *root = [NSDictionary dictionaryWithContentsOfFile:path];
    if (root == nil) {
        NSLog(@"[AW] cards: cannot read %@", path);
        loadFailed = YES;
        return NO;
    }
    int version = [[root objectForKey:@"version"] intValue];
    if (version > AW_CARDS_VERSION) {
        NSLog(@"[AW] cards: newer format (version %d) %@", version, path);
        loadFailed = YES;
        return NO;
    }

    targetType = [[root objectForKey:@"targetType"] intValue];     // 無ければ 0（目標なし）
    targetCount = [[root objectForKey:@"targetCount"] intValue];

    // 見出しの短い名前（形の合わないものは読み飛ばす）
    NSArray *names = [root objectForKey:@"headingNames"];
    if ([names isKindOfClass:[NSArray class]]) {
        NSMutableArray *good = [NSMutableArray array];
        unsigned int n;
        for (n = 0; n < [names count]; n++) {
            NSDictionary *d = [names objectAtIndex:n];
            if ([d isKindOfClass:[NSDictionary class]]
                && [[d objectForKey:@"headingPath"] isKindOfClass:[NSString class]]
                && [[d objectForKey:@"name"] isKindOfClass:[NSString class]]
                && [[d objectForKey:@"name"] length] > 0) {
                [good addObject:d];
            }
        }
        [self setHeadingNames:good];
    }

    NSArray *list = [root objectForKey:@"cards"];
    if ([list isKindOfClass:[NSArray class]]) {
        unsigned int i;
        for (i = 0; i < [list count]; i++) {
            NSDictionary *d = [list objectAtIndex:i];
            if ([d isKindOfClass:[NSDictionary class]]) {
                AWCard *card = [[AWCard alloc] initWithDictionary:d];
                [cards addObject:card];
                [card release];
            }
        }
    }
    NSLog(@"[AW] cards: loaded %u cards", (unsigned int)[cards count]);
    return YES;
}

- (BOOL)writeToFile:(NSString *)path
{
    if (loadFailed) {
        NSLog(@"[AW] cards: not saved (file could not be read) %@", path);
        return NO;
    }

    NSArray *sorted = [self sortedCards];
    NSMutableArray *list = [NSMutableArray arrayWithCapacity:[sorted count]];
    unsigned int i;
    for (i = 0; i < [sorted count]; i++) {
        AWCard *card = [sorted objectAtIndex:i];
        [list addObject:[card dictionaryRepresentation]];
    }
    NSMutableDictionary *root = [NSMutableDictionary dictionaryWithObjectsAndKeys:
                                    [NSNumber numberWithInt:AW_CARDS_VERSION], @"version",
                                    list, @"cards",
                                    nil];
    if (targetType != 0) {
        // 目標字数（古い版の LightWriter は知らない項目として読み飛ばす）
        [root setObject:[NSNumber numberWithInt:targetType] forKey:@"targetType"];
        [root setObject:[NSNumber numberWithInt:targetCount] forKey:@"targetCount"];
    }
    if ([headingNames count] > 0) {
        // 見出しの短い名前（これも古い版は読み飛ばす）
        [root setObject:headingNames forKey:@"headingNames"];
    }
    BOOL ok = [root writeToFile:path atomically:YES];
    if (!ok) {
        NSLog(@"[AW] cards: write failed %@", path);
    }
    return ok;
}

- (BOOL)loadFailed
{
    return loadFailed;
}

- (unsigned int)count
{
    return [cards count];
}

- (unsigned int)uncheckedCount
{
    unsigned int count = 0;
    unsigned int i;
    for (i = 0; i < [cards count]; i++) {
        AWCard *card = [cards objectAtIndex:i];
        if (![card isDone]) {
            count++;
        }
    }
    return count;
}

- (NSArray *)sortedCards
{
    return [cards sortedArrayUsingSelector:@selector(compareOrder:)];
}

- (int)nextOrder
{
    int max = -1;
    unsigned int i;
    for (i = 0; i < [cards count]; i++) {
        AWCard *card = [cards objectAtIndex:i];
        if ([card order] > max) {
            max = [card order];
        }
    }
    return max + 1;
}

- (int)targetType
{
    return targetType;
}

- (int)targetCount
{
    return targetCount;
}

- (void)setTargetType:(int)type count:(int)count
{
    targetType = type;
    targetCount = count;
}

- (NSArray *)headingNames
{
    return headingNames;
}

- (void)setHeadingNames:(NSArray *)names
{
    if (names != headingNames) {
        [headingNames release];
        headingNames = [names copy];
    }
}

- (void)addCard:(AWCard *)card
{
    [cards addObject:card];
}

- (void)removeCard:(AWCard *)card
{
    [cards removeObjectIdenticalTo:card];
}

@end
