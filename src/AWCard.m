// AWCard.m

#import "AWCard.h"

// 辞書の項目名
#define K_ID            @"id"
#define K_TEXT          @"text"
#define K_DONE          @"done"
#define K_ORDER         @"order"
#define K_HEADING_PATH  @"headingPath"
#define K_HEADING_INDEX @"headingIndex"
#define K_ANCHOR        @"anchor"
#define K_OFFSET        @"offset"
#define K_COLOR         @"color"

// 一意の文字列（UUID）を作る
static NSString *AWMakeUniqueID(void)
{
    CFUUIDRef uuid = CFUUIDCreate(NULL);
    CFStringRef string = CFUUIDCreateString(NULL, uuid);
    CFRelease(uuid);
    return [(NSString *)string autorelease];
}

@implementation AWCard

+ (AWCard *)card
{
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    [d setObject:AWMakeUniqueID() forKey:K_ID];
    [d setObject:@"" forKey:K_TEXT];
    [d setObject:[NSNumber numberWithBool:NO] forKey:K_DONE];
    [d setObject:[NSNumber numberWithInt:0] forKey:K_ORDER];
    [d setObject:@"" forKey:K_HEADING_PATH];
    [d setObject:[NSNumber numberWithInt:0] forKey:K_HEADING_INDEX];
    [d setObject:@"" forKey:K_ANCHOR];
    [d setObject:[NSNumber numberWithInt:0] forKey:K_OFFSET];
    return [[[AWCard alloc] initWithDictionary:d] autorelease];
}

- (id)initWithDictionary:(NSDictionary *)dictionary
{
    self = [super init];
    if (self != nil) {
        dict = [dictionary mutableCopy];
        if ([dict objectForKey:K_ID] == nil) {
            [dict setObject:AWMakeUniqueID() forKey:K_ID];   // id が無いカードには作ってつける
        }
    }
    return self;
}

- (void)dealloc
{
    [dict release];
    [super dealloc];
}

- (NSDictionary *)dictionaryRepresentation
{
    return [[dict copy] autorelease];
}

// 文字の項目を取り出す（無い・文字でないときは空文字）
- (NSString *)stringForKey:(NSString *)key
{
    id value = [dict objectForKey:key];
    if ([value isKindOfClass:[NSString class]]) {
        return value;
    }
    return @"";
}

// 数の項目を取り出す（無いときは 0）
- (int)intForKey:(NSString *)key
{
    id value = [dict objectForKey:key];
    if ([value respondsToSelector:@selector(intValue)]) {
        return [(NSNumber *)value intValue];
    }
    return 0;
}

- (NSString *)cardID
{
    return [self stringForKey:K_ID];
}

- (NSString *)text
{
    return [self stringForKey:K_TEXT];
}

- (void)setText:(NSString *)text
{
    [dict setObject:[[text copy] autorelease] forKey:K_TEXT];
}

- (BOOL)isDone
{
    return [self intForKey:K_DONE] != 0;
}

- (void)setDone:(BOOL)done
{
    [dict setObject:[NSNumber numberWithBool:done] forKey:K_DONE];
}

- (int)order
{
    return [self intForKey:K_ORDER];
}

- (void)setOrder:(int)order
{
    [dict setObject:[NSNumber numberWithInt:order] forKey:K_ORDER];
}

- (int)color
{
    return [self intForKey:K_COLOR];   // 古いファイルには無いので 0（黄）になる
}

- (void)setColor:(int)color
{
    [dict setObject:[NSNumber numberWithInt:color] forKey:K_COLOR];
}

#pragma mark 結びつき

- (BOOL)isLinked
{
    return [[self headingPath] length] > 0 || [[self anchor] length] > 0;
}

- (NSString *)headingPath
{
    return [self stringForKey:K_HEADING_PATH];
}

- (int)headingIndex
{
    return [self intForKey:K_HEADING_INDEX];
}

- (NSString *)anchor
{
    return [self stringForKey:K_ANCHOR];
}

- (int)offset
{
    return [self intForKey:K_OFFSET];
}

- (void)setLinkWithHeadingPath:(NSString *)path headingIndex:(int)index
                        anchor:(NSString *)anchor offset:(int)offset
{
    [dict setObject:[[path copy] autorelease] forKey:K_HEADING_PATH];
    [dict setObject:[NSNumber numberWithInt:index] forKey:K_HEADING_INDEX];
    [dict setObject:[[anchor copy] autorelease] forKey:K_ANCHOR];
    [dict setObject:[NSNumber numberWithInt:offset] forKey:K_OFFSET];
}

- (void)setOffset:(int)offset
{
    [dict setObject:[NSNumber numberWithInt:offset] forKey:K_OFFSET];
}

- (void)removeLink
{
    [self setLinkWithHeadingPath:@"" headingIndex:0 anchor:@"" offset:0];
}

- (NSComparisonResult)compareOrder:(AWCard *)other
{
    int a = [self order];
    int b = [other order];
    if (a < b) {
        return NSOrderedAscending;
    }
    if (a > b) {
        return NSOrderedDescending;
    }
    return NSOrderedSame;
}

@end
