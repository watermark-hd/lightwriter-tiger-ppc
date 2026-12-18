// AWRuby.m

#import "AWRuby.h"
#import "AWCommon.h"   // NSUInteger（Tiger の SDK には無いので AWCommon.h で決めている）

#define AW_BAR          0xFF5C   // ｜（全角の縦線）
#define AW_RUBY_OPEN    0x300A   // 《
#define AW_RUBY_CLOSE   0x300B   // 》

// 漢字（「漢字《かんじ》」の書き方で、ルビが掛かる字）なら YES
static BOOL AWIsKanji(unichar c)
{
    return (c >= 0x4E00 && c <= 0x9FFF)    // ふつうの漢字
        || (c >= 0x3400 && c <= 0x4DBF)    // 拡張 A
        || (c >= 0xF900 && c <= 0xFAFF)    // 互換漢字
        || c == 0x3005 || c == 0x3006 || c == 0x3007   // 々 〆 〇
        || c == 0x30F5 || c == 0x30F6;                 // ヵ ヶ
}

// from から先で ch が最初に出てくる位置（無ければ NSNotFound）
static NSUInteger AWFind(const unichar *chars, unsigned int length, unsigned int from, unichar ch)
{
    unsigned int i;
    for (i = from; i < length; i++) {
        if (chars[i] == ch) {
            return i;
        }
    }
    return NSNotFound;
}

@implementation AWRuby

+ (NSArray *)segmentsOfString:(NSString *)line enabled:(BOOL)enabled
{
    NSMutableArray *segments = [NSMutableArray array];
    unsigned int length = [line length];
    unichar openChar = AW_RUBY_OPEN;
    NSString *openString = [NSString stringWithCharacters:&openChar length:1];
    if (!enabled || length == 0 || [line rangeOfString:openString].location == NSNotFound) {
        // ルビの書き方が無い（ほとんどの段落はこれ。速く済ませる）
        if (length > 0) {
            [segments addObject:[NSDictionary dictionaryWithObject:line forKey:AW_RUBY_TEXT]];
        }
        return segments;
    }

    unichar *chars = (unichar *)malloc(sizeof(unichar) * length);
    if (chars == NULL) {
        [segments addObject:[NSDictionary dictionaryWithObject:line forKey:AW_RUBY_TEXT]];
        return segments;
    }
    [line getCharacters:chars];

    unsigned int plainStart = 0;   // まだ切れはしにしていない、ふつうの文字の始まり
    unsigned int i = 0;
    while (i < length) {
        unichar c = chars[i];
        NSUInteger baseStart = NSNotFound, open = NSNotFound;   // NSNotFound を入れるので NSUInteger（64bit 対応）
        if (c == AW_BAR) {
            // ｜親文字《ルビ》
            open = AWFind(chars, length, i + 1, AW_RUBY_OPEN);
            if (open != NSNotFound && open > i + 1) {
                baseStart = i + 1;
            }
        } else if (c == AW_RUBY_OPEN) {
            // 漢字《ルビ》：直前に続く漢字を親文字にする
            unsigned int m = i;
            while (m > plainStart && AWIsKanji(chars[m - 1])) {
                m--;
            }
            if (m < i) {
                baseStart = m;
                open = i;
            }
        }
        NSUInteger close = (open != NSNotFound) ? AWFind(chars, length, open + 1, AW_RUBY_CLOSE) : NSNotFound;
        if (baseStart == NSNotFound || close == NSNotFound || close == open + 1) {
            i++;   // ルビの書き方ではない（《 だけ、》が無い、ルビが空）
            continue;
        }
        // ここまでのふつうの文字（｜ の場合は ｜ の手前まで）
        unsigned int plainEnd = (c == AW_BAR) ? i : baseStart;
        if (plainEnd > plainStart) {
            [segments addObject:[NSDictionary dictionaryWithObject:
                                    [NSString stringWithCharacters:chars + plainStart length:plainEnd - plainStart]
                                                            forKey:AW_RUBY_TEXT]];
        }
        // ルビつきの文字
        NSString *base = [NSString stringWithCharacters:chars + baseStart length:open - baseStart];
        NSString *ruby = [NSString stringWithCharacters:chars + open + 1 length:close - open - 1];
        [segments addObject:[NSDictionary dictionaryWithObjectsAndKeys:
                                base, AW_RUBY_TEXT, ruby, AW_RUBY_RUBY, nil]];
        i = close + 1;
        plainStart = i;
    }
    if (plainStart < length) {
        [segments addObject:[NSDictionary dictionaryWithObject:
                                [NSString stringWithCharacters:chars + plainStart length:length - plainStart]
                                                        forKey:AW_RUBY_TEXT]];
    }
    free(chars);
    return segments;
}

@end
