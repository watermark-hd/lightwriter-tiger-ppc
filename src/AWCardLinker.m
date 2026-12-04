// AWCardLinker.m

#import "AWCardLinker.h"
#import "AWCard.h"
#import "AWHeading.h"
#import "AWOutlineParser.h"

@implementation AWCardLinker

// 経路と何番目かが一致する見出しの番号を返す（無ければ -1）
+ (int)indexOfHeadingWithPath:(NSString *)path index:(int)pathIndex inHeadings:(NSArray *)headings
{
    unsigned int i;
    for (i = 0; i < [headings count]; i++) {
        AWHeading *heading = [headings objectAtIndex:i];
        if ([heading pathIndex] == pathIndex && [[heading path] isEqualToString:path]) {
            return (int)i;
        }
    }
    return -1;
}

+ (AWLinkStatus)resolveCard:(AWCard *)card
                     inText:(NSString *)text
                   headings:(NSArray *)headings
                      range:(NSRange *)range
{
    unsigned int length = [text length];
    NSString *path = [card headingPath];
    NSString *anchor = [card anchor];
    *range = NSMakeRange(0, 0);

    if (![card isLinked]) {
        return AWLinkNone;
    }

    // 1. 見出しを探す
    int index = -1;
    if ([path length] > 0) {
        index = [self indexOfHeadingWithPath:path index:[card headingIndex] inHeadings:headings];
    }

    if (index >= 0) {
        AWHeading *heading = [headings objectAtIndex:index];
        unsigned int start = MIN([heading location], length);
        unsigned int end = length;
        if (index + 1 < (int)[headings count]) {
            AWHeading *next = [headings objectAtIndex:index + 1];
            end = MIN([next location], length);
        }
        if (end < start) {
            end = start;
        }

        // 3. 見出しそのものに結びついている
        if ([anchor length] == 0) {
            *range = NSMakeRange(start, 0);
            return AWLinkHeading;
        }

        // 2. 見出しの範囲で文章を探す
        NSRange found = [text rangeOfString:anchor options:0 range:NSMakeRange(start, end - start)];
        if (found.location != NSNotFound) {
            *range = found;
            return AWLinkFound;
        }

        // 4. 見つからなければ、見出しから offset 文字目のあたり
        unsigned int guess = start + (unsigned int)MAX(0, [card offset]);
        if (guess > end) {
            guess = end;
        }
        // 行の途中に飛ぶと見づらいので、その行の先頭にそろえる
        guess = [text lineRangeForRange:NSMakeRange(MIN(guess, length), 0)].location;
        if (guess < start) {
            guess = start;
        }
        *range = NSMakeRange(guess, 0);
        return AWLinkMoved;
    }

    // 5. 見出しが無い（または見出しなしで結びつけた）ときは、本文全体で文章を探す
    if ([anchor length] > 0) {
        NSRange found = [text rangeOfString:anchor];
        if (found.location != NSNotFound) {
            *range = found;
            return AWLinkFound;
        }
    }
    return AWLinkBroken;
}

+ (BOOL)linkCard:(AWCard *)card
       selection:(NSRange)selection
          inText:(NSString *)text
        headings:(NSArray *)headings
{
    unsigned int length = [text length];
    if (selection.location > length) {
        return NO;
    }
    if (NSMaxRange(selection) > length) {
        selection.length = length - selection.location;
    }

    // 選んだ文章の先頭 20 字（改行があればその手前まで）を記録する
    NSString *anchor = @"";
    if (selection.length > 0) {
        NSString *selected = [text substringWithRange:selection];
        NSRange newline = [selected rangeOfString:@"\n"];
        if (newline.location != NSNotFound) {
            selected = [selected substringToIndex:newline.location];
        }
        if ([selected length] > AW_ANCHOR_LENGTH) {
            selected = [selected substringToIndex:AW_ANCHOR_LENGTH];
        }
        anchor = selected;
    }

    int index = [AWOutlineParser indexOfHeadingAtLocation:selection.location inHeadings:headings];
    if (index < 0) {
        // 最初の見出しより前。文章を選んでいれば、見出しなしで文章だけに結びつける
        if ([anchor length] == 0) {
            return NO;
        }
        [card setLinkWithHeadingPath:@"" headingIndex:0 anchor:anchor offset:(int)selection.location];
        return YES;
    }

    AWHeading *heading = [headings objectAtIndex:index];
    int offset = (int)selection.location - (int)[heading location];
    if ([anchor length] == 0) {
        offset = 0;
    }
    [card setLinkWithHeadingPath:[heading path] headingIndex:[heading pathIndex]
                          anchor:anchor offset:offset];
    return YES;
}

@end
