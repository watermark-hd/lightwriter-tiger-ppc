// AWHeadingNames.m

#import "AWHeadingNames.h"
#import "AWHeading.h"

#define K_PATH   @"headingPath"
#define K_INDEX  @"headingIndex"
#define K_TITLE  @"title"
#define K_NAME   @"name"

// 見出しを見分ける鍵（何番目か＋経路）
static NSString *AWKey(int index, NSString *path)
{
    return [NSString stringWithFormat:@"%d\t%@", index, path];
}

static NSDictionary *AWEntry(AWHeading *heading)
{
    return [NSDictionary dictionaryWithObjectsAndKeys:
               [heading path], K_PATH,
               [NSNumber numberWithInt:[heading pathIndex]], K_INDEX,
               [heading title], K_TITLE,
               [heading shortName], K_NAME, nil];
}

@implementation AWHeadingNames

- (id)init
{
    self = [super init];
    if (self != nil) {
        unused = [[NSMutableArray alloc] init];
    }
    return self;
}

- (void)dealloc
{
    [unused release];
    [super dealloc];
}

- (void)setEntries:(NSArray *)entries
{
    [unused setArray:(entries != nil) ? entries : [NSArray array]];
    fresh = YES;
}

- (BOOL)isFresh
{
    return fresh;
}

// ファイルから読んだ名前を、経路と番号が同じ見出しに付ける
- (void)applyFreshToHeadings:(NSArray *)headings
{
    NSMutableDictionary *table = [NSMutableDictionary dictionary];
    unsigned int i;
    for (i = 0; i < [headings count]; i++) {
        AWHeading *heading = [headings objectAtIndex:i];
        [heading setShortName:nil];
        [table setObject:heading forKey:AWKey([heading pathIndex], [heading path])];
    }
    NSMutableArray *rest = [NSMutableArray array];
    for (i = 0; i < [unused count]; i++) {
        NSDictionary *entry = [unused objectAtIndex:i];
        AWHeading *heading = [table objectForKey:AWKey([[entry objectForKey:K_INDEX] intValue],
                                                       [entry objectForKey:K_PATH])];
        if (heading != nil) {
            [heading setShortName:[entry objectForKey:K_NAME]];
        } else {
            [rest addObject:entry];
        }
    }
    [unused setArray:rest];
    fresh = NO;
}

- (void)applyToHeadings:(NSArray *)newHeadings from:(NSArray *)oldHeadings
{
    if (fresh) {
        [self applyFreshToHeadings:newHeadings];
        return;
    }
    int oldCount = [oldHeadings count];
    int newCount = [newHeadings count];
    int i, j;

    // 1. 前から同じ見出しが続く間と、後ろから同じ見出しが続く間は、そのまま引き継ぐ
    int head = 0;
    while (head < oldCount && head < newCount
           && [(AWHeading *)[oldHeadings objectAtIndex:head] isSameHeadingAs:[newHeadings objectAtIndex:head]]) {
        [(AWHeading *)[newHeadings objectAtIndex:head] setShortName:[[oldHeadings objectAtIndex:head] shortName]];
        head++;
    }
    int oldEnd = oldCount, newEnd = newCount;
    while (oldEnd > head && newEnd > head
           && [(AWHeading *)[oldHeadings objectAtIndex:oldEnd - 1] isSameHeadingAs:[newHeadings objectAtIndex:newEnd - 1]]) {
        oldEnd--;
        newEnd--;
        [(AWHeading *)[newHeadings objectAtIndex:newEnd] setShortName:[[oldHeadings objectAtIndex:oldEnd] shortName]];
    }

    // 2. 間の変わった所：まず文字が同じ見出しどうし（章の移動・大きさの変更）
    NSMutableArray *oldRest = [NSMutableArray array];
    NSMutableArray *newRest = [NSMutableArray array];
    for (i = head; i < newEnd; i++) {
        [newRest addObject:[newHeadings objectAtIndex:i]];
    }
    for (i = head; i < oldEnd; i++) {
        AWHeading *before = [oldHeadings objectAtIndex:i];
        BOOL found = NO;
        for (j = 0; j < (int)[newRest count] && !found; j++) {
            AWHeading *after = [newRest objectAtIndex:j];
            if ([[after title] isEqualToString:[before title]]) {
                [after setShortName:[before shortName]];
                [newRest removeObjectAtIndex:j];
                found = YES;
            }
        }
        if (!found) {
            [oldRest addObject:before];
        }
    }

    // 3. 残りが同じ数なら、見出しの文字を打ち直したものとして順に引き継ぐ
    if ([oldRest count] == [newRest count]) {
        for (i = 0; i < (int)[oldRest count]; i++) {
            [(AWHeading *)[newRest objectAtIndex:i] setShortName:[[oldRest objectAtIndex:i] shortName]];
        }
        return;
    }

    // 4. 新しくできた見出しは、前に消した見出しと文字が同じなら、とっておいた名前を付ける
    for (i = 0; i < (int)[newRest count]; i++) {
        AWHeading *after = [newRest objectAtIndex:i];
        for (j = [unused count] - 1; j >= 0; j--) {   // 後から消したものを先に
            NSDictionary *entry = [unused objectAtIndex:j];
            if ([[entry objectForKey:K_TITLE] isEqualToString:[after title]]) {
                [after setShortName:[entry objectForKey:K_NAME]];
                [unused removeObjectAtIndex:j];
                break;
            }
        }
    }
    // 5. 無くなった見出しの名前はとっておく
    for (i = 0; i < (int)[oldRest count]; i++) {
        AWHeading *before = [oldRest objectAtIndex:i];
        if ([before shortName] != nil) {
            [unused addObject:AWEntry(before)];
        }
    }
}

- (NSArray *)entriesForHeadings:(NSArray *)headings
{
    NSMutableArray *list = [NSMutableArray array];
    NSMutableSet *keys = [NSMutableSet set];
    unsigned int i;
    for (i = 0; i < [headings count]; i++) {
        AWHeading *heading = [headings objectAtIndex:i];
        [keys addObject:AWKey([heading pathIndex], [heading path])];
        if ([heading shortName] != nil) {
            [list addObject:AWEntry(heading)];
        }
    }
    // とっておいた名前も残す。ただし、同じ経路の別の見出しが今あるものは、次に開いたとき取り違えるので残さない
    for (i = 0; i < [unused count]; i++) {
        NSDictionary *entry = [unused objectAtIndex:i];
        if (![keys containsObject:AWKey([[entry objectForKey:K_INDEX] intValue], [entry objectForKey:K_PATH])]) {
            [list addObject:entry];
        }
    }
    return list;
}

@end
