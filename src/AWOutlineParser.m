// AWOutlineParser.m

#import "AWOutlineParser.h"
#import "AWHeading.h"
#import "AWCommon.h"

#define AW_CHAR_BLACK_SQUARE  0x25A0   // ■
#define AW_CHAR_WHITE_SQUARE  0x25A1   // □
#define AW_CHAR_IDEO_SPACE    0x3000   // 全角スペース

@implementation AWOutlineParser

+ (int)headingLevelInString:(NSString *)text
                  lineStart:(unsigned int)lineStart
                contentsEnd:(unsigned int)contentsEnd
                 titleStart:(unsigned int *)titleStart
{
    if (lineStart >= contentsEnd) {
        return 0;   // 空行
    }
    unichar c = [text characterAtIndex:lineStart];
    int level = 0;
    unsigned int p = lineStart;

    if (c == '#') {
        while (p < contentsEnd && [text characterAtIndex:p] == '#') {
            p++;
        }
        level = p - lineStart;
        if (level > 3) {
            return 0;   // #### 以上は見出しにしない
        }
    } else if (c == AW_CHAR_BLACK_SQUARE) {
        level = 1;
        p++;
    } else if (c == AW_CHAR_WHITE_SQUARE) {
        level = 2;
        p++;
    } else {
        return 0;
    }

    // 記号の後のスペースを飛ばす
    while (p < contentsEnd) {
        unichar s = [text characterAtIndex:p];
        if (s == ' ' || s == '\t' || s == AW_CHAR_IDEO_SPACE) {
            p++;
        } else {
            break;
        }
    }
    if (titleStart != NULL) {
        *titleStart = p;
    }
    return level;
}

+ (NSArray *)headingsInString:(NSString *)text
{
    NSMutableArray *result = [NSMutableArray array];
    unsigned int length = [text length];
    unsigned int lineStart = 0;
    unsigned int lineEnd = 0;
    unsigned int contentsEnd = 0;

    // 1 行ずつ調べる。見出しかどうかは行頭の文字だけで決まるので、
    // 見出しでない行は 1 文字見るだけで次へ進む（速さのため）。
    while (lineEnd < length) {
        [text getLineStart:&lineStart end:&lineEnd contentsEnd:&contentsEnd
                  forRange:NSMakeRange(lineEnd, 0)];

        if (lineStart >= contentsEnd) {
            continue;   // 空行
        }

        unsigned int p;
        int level = [self headingLevelInString:text lineStart:lineStart contentsEnd:contentsEnd titleStart:&p];
        if (level == 0) {
            continue;
        }

        NSString *title = [text substringWithRange:NSMakeRange(p, contentsEnd - p)];
        AWHeading *heading = [[AWHeading alloc] initWithLevel:level
                                                        title:title
                                                     location:lineStart];
        [result addObject:heading];
        [heading release];
    }

    return result;
}

+ (NSArray *)buildTreeFromHeadings:(NSArray *)headings
{
    NSMutableArray *roots = [NSMutableArray array];
    AWHeading *lastAtLevel[4] = { nil, nil, nil, nil };   // 各階層で最後に出てきた見出し
    NSMutableDictionary *pathCounts = [NSMutableDictionary dictionary];   // 経路ごとの出てきた回数
    unsigned int count = [headings count];
    unsigned int i;

    for (i = 0; i < count; i++) {
        AWHeading *heading = [headings objectAtIndex:i];
        int level = [heading level];
        int l;

        // 自分より浅い階層で、いちばん近いものを親にする
        AWHeading *parent = nil;
        for (l = level - 1; l >= 1; l--) {
            if (lastAtLevel[l] != nil) {
                parent = lastAtLevel[l];
                break;
            }
        }

        if (parent != nil) {
            [parent addChild:heading];
            [heading setParent:parent];
            [heading setPath:[NSString stringWithFormat:@"%@/%@", [parent path], [heading title]]];
        } else {
            [roots addObject:heading];
            [heading setPath:[heading title]];
        }

        // 同じ経路の見出しが前にもあれば、何番目かを記録する（カードの結びつけに使う）
        NSString *path = [heading path];
        int seen = [[pathCounts objectForKey:path] intValue];
        [heading setPathIndex:seen];
        [pathCounts setObject:[NSNumber numberWithInt:seen + 1] forKey:path];

        lastAtLevel[level] = heading;
        for (l = level + 1; l <= 3; l++) {
            lastAtLevel[l] = nil;   // 新しい見出しの下に、前の子が続かないようにする
        }
    }
    return roots;
}

+ (int)indexOfHeadingAtLocation:(unsigned int)location inHeadings:(NSArray *)headings
{
    // 二分探索：location 以下で、いちばん後ろの見出しを探す
    int low = 0;
    int high = (int)[headings count] - 1;
    int found = -1;

    while (low <= high) {
        int mid = (low + high) / 2;
        AWHeading *heading = [headings objectAtIndex:mid];   // 型を書く（id のままだと NSTextTab の location と取り違える）
        if ([heading location] <= location) {
            found = mid;
            low = mid + 1;
        } else {
            high = mid - 1;
        }
    }
    return found;
}

+ (unsigned int)characterCountOfString:(NSString *)text range:(NSRange)range
{
    unichar buffer[4096];
    unsigned int count = 0;
    unsigned int pos = range.location;
    unsigned int end = NSMaxRange(range);

    // 4096 文字ずつ取り出して数える（1 文字ずつメソッドを呼ぶより速い）
    while (pos < end) {
        unsigned int n = end - pos;
        unsigned int i;
        if (n > 4096) {
            n = 4096;
        }
        [text getCharacters:buffer range:NSMakeRange(pos, n)];
        for (i = 0; i < n; i++) {
            unichar c = buffer[i];
            if (c == '\n' || c == '\r') {
                continue;   // 改行は数えない
            }
            if (c >= 0xDC00 && c <= 0xDFFF) {
                continue;   // 2 つで 1 文字の組の後ろ半分は数えない
            }
            count++;
        }
        pos += n;
    }
    return count;
}

+ (unsigned int)wordCountOfString:(NSString *)text range:(NSRange)range
{
    unichar buffer[4096];
    unsigned int count = 0;
    unsigned int pos = range.location;
    unsigned int end = NSMaxRange(range);
    BOOL inWord = NO;       // まとまりの途中か
    BOOL hasLetter = NO;    // 今のまとまりに英字か数字があるか

    while (pos < end) {
        unsigned int n = end - pos;
        unsigned int i;
        if (n > 4096) {
            n = 4096;
        }
        [text getCharacters:buffer range:NSMakeRange(pos, n)];
        for (i = 0; i < n; i++) {
            unichar c = buffer[i];
            BOOL space = (c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == 0x3000 || c == 0x00A0);
            BOOL eastAsian = (c >= 0x3040 && c <= 0x9FFF) || (c >= 0xF900 && c <= 0xFAFF);   // かな・漢字
            if (space || eastAsian) {
                if (inWord && hasLetter) {
                    count++;   // まとまりが終わった
                }
                inWord = NO;
                hasLetter = NO;
                if (eastAsian) {
                    count++;   // 日本語の字は 1 字で 1 語
                }
                continue;
            }
            inWord = YES;
            if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9')
                || (c >= 0x00C0 && c < 0x2000) || (c >= 0xFF10 && c <= 0xFF5A)) {
                hasLetter = YES;   // 英字・数字（アクセントつきの字や全角の英数字も）
            }
        }
        pos += n;
    }
    if (inWord && hasLetter) {
        count++;
    }
    return count;
}

+ (unsigned int)countOfString:(NSString *)text range:(NSRange)range
{
    if (AWIsJapanese()) {
        return [self characterCountOfString:text range:range];
    }
    return [self wordCountOfString:text range:range];
}

@end
