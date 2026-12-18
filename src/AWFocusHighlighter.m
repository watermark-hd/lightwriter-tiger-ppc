// AWFocusHighlighter.m

#import "AWFocusHighlighter.h"
#import "AWDocument.h"

// 見えている部分の上と下に、さらに何画面分まで色を付けておくか（速くスクロールしても薄くなり損ねないように）
#define AW_FOCUS_MARGIN_SCREENS 1.0

// 文の終わりの字（「.」は別に扱う）
static BOOL AWIsSentenceEnd(unichar c)
{
    return c == 0x3002 /* 。 */ || c == 0xFF01 /* ！ */ || c == 0xFF1F /* ？ */
        || c == 0xFF0E /* ． */ || c == 0xFF61 /* ｡ */ || c == '!' || c == '?';
}

// 文の終わりのあとに続けて、前の文に含める閉じかっこ
static BOOL AWIsCloser(unichar c)
{
    return c == 0x300D /* 」 */ || c == 0x300F /* 』 */ || c == 0xFF09 /* ） */ || c == ')'
        || c == 0x201D /* ” */ || c == '"' || c == '\'' || c == 0x2019 /* ’ */ || c == 0x3011 /* 】 */;
}

static BOOL AWIsSpace(unichar c)
{
    return c == ' ' || c == '\t' || c == 0x3000 /* 全角の空白 */;
}

// i の字が文の終わりか。「.」は、そのあとが空白・閉じかっこ・段落の終わりのときだけ（3.14 や e.g. の途中で切らない）
static BOOL AWIsEndAt(NSString *s, unsigned int i, unsigned int paraEnd)
{
    unichar c = [s characterAtIndex:i];
    if (AWIsSentenceEnd(c)) {
        return YES;
    }
    if (c == '.') {
        if (i + 1 >= paraEnd) {
            return YES;
        }
        unichar next = [s characterAtIndex:i + 1];
        return AWIsSpace(next) || AWIsCloser(next);
    }
    return NO;
}

// i が閉じかっこで、その前（閉じかっこを飛ばして）が文の終わりなら、その文の終わりの位置を返す。違えば i のまま
static unsigned int AWBackToEnd(NSString *s, unsigned int i, unsigned int paraStart, unsigned int paraEnd)
{
    unsigned int j = i;
    while (j > paraStart && AWIsCloser([s characterAtIndex:j])) {
        j--;
        if (AWIsEndAt(s, j, paraEnd)) {
            return j;
        }
    }
    return i;
}

// p の字を含む文の始まり
static unsigned int AWSentenceStart(NSString *s, unsigned int p, unsigned int paraStart, unsigned int paraEnd)
{
    unsigned int j = p;
    while (j > paraStart) {
        // j の直前（閉じかっこは飛ばす）が文の終わりなら、j が文の始まり
        unsigned int i = j - 1;
        while (i > paraStart && AWIsCloser([s characterAtIndex:i])) {
            i--;
        }
        if (AWIsEndAt(s, i, paraEnd)) {
            break;
        }
        j--;
    }
    // 文の頭の空白は含めない
    while (j < p && AWIsSpace([s characterAtIndex:j])) {
        j++;
    }
    return j;
}

// p の字を含む文の終わり（その次の位置）。文の終わりの字と、続く閉じかっこまで含める
static unsigned int AWSentenceEnd(NSString *s, unsigned int p, unsigned int paraEnd)
{
    unsigned int k = p;
    while (k < paraEnd) {
        if (AWIsEndAt(s, k, paraEnd)) {
            k++;
            while (k < paraEnd && (AWIsCloser([s characterAtIndex:k]) || AWIsSentenceEnd([s characterAtIndex:k]))) {
                k++;
            }
            return k;
        }
        k++;
    }
    return paraEnd;
}

@implementation AWFocusHighlighter

+ (NSRange)focusRangeInString:(NSString *)string selection:(NSRange)selection mode:(int)aMode
{
    unsigned int length = [string length];
    if (length == 0 || aMode == AW_FOCUS_NONE) {
        return NSMakeRange(0, 0);
    }
    if (selection.location > length) {
        selection = NSMakeRange(length, 0);
    }
    NSRange paragraph = [string paragraphRangeForRange:selection];
    if (aMode == AW_FOCUS_PARAGRAPH) {
        return paragraph;
    }

    // 段落の終わり（改行の手前）
    unsigned int paraStart = paragraph.location;
    unsigned int paraEnd = NSMaxRange(paragraph);
    while (paraEnd > paraStart) {
        unichar c = [string characterAtIndex:paraEnd - 1];
        if (c != '\n' && c != '\r') {
            break;
        }
        paraEnd--;
    }
    if (paraEnd == paraStart) {
        return NSMakeRange(paraStart, 0);   // 空の行
    }

    // 調べる字：カーソルの直前の字（「。」を打った直後は、打ち終えた文を濃いままにしておく）。
    // 段落の頭にカーソルがあるときは、その字
    unsigned int first = selection.location;
    if (selection.length == 0 && first > paraStart) {
        first--;
    }
    if (first >= paraEnd) {
        first = paraEnd - 1;
    }
    unsigned int last = (selection.length > 0) ? NSMaxRange(selection) - 1 : first;
    if (last >= paraEnd) {
        last = paraEnd - 1;
    }
    if (last < first) {
        last = first;
    }
    first = AWBackToEnd(string, first, paraStart, paraEnd);   // 「。」」の 」の直後も、打ち終えた文
    last = AWBackToEnd(string, last, paraStart, paraEnd);

    unsigned int start = AWSentenceStart(string, first, paraStart, paraEnd);
    unsigned int end = AWSentenceEnd(string, last, paraEnd);
    if (end < start) {
        end = start;
    }
    return NSMakeRange(start, end - start);
}

- (id)initWithTextView:(NSTextView *)aTextView
{
    self = [super init];
    if (self != nil) {
        textView = aTextView;
        appliedRange = NSMakeRange(0, 0);
        focusRange = NSMakeRange(NSNotFound, 0);
    }
    return self;
}

- (int)mode
{
    return mode;
}

- (void)setMode:(int)aMode
{
    if (mode != aMode) {
        mode = aMode;
        [self refresh];
    }
}

- (void)detach
{
    [NSObject cancelPreviousPerformRequestsWithTarget:self];   // 後回しにした update を取り消す
    textView = nil;
}

// 付けてある一時的な色を消す
- (void)clear
{
    NSLayoutManager *layoutManager = [textView layoutManager];
    unsigned int length = [[textView textStorage] length];
    if (layoutManager == nil || appliedRange.length == 0 || appliedRange.location >= length) {
        appliedRange = NSMakeRange(0, 0);
        return;
    }
    NSRange range = NSIntersectionRange(appliedRange, NSMakeRange(0, length));
    [layoutManager removeTemporaryAttribute:NSForegroundColorAttributeName forCharacterRange:range];
    appliedRange = NSMakeRange(0, 0);
}

// いま見えている部分（上下に少し余分をとる）の字の範囲
- (NSRange)visibleCharacterRange
{
    NSLayoutManager *layoutManager = [textView layoutManager];
    NSTextContainer *container = [textView textContainer];
    NSRect visible = [textView visibleRect];
    float margin = visible.size.height * AW_FOCUS_MARGIN_SCREENS;
    visible.origin.y -= margin;
    visible.size.height += margin * 2;
    NSPoint origin = [textView textContainerOrigin];
    visible.origin.x -= origin.x;
    visible.origin.y -= origin.y;
    // まだ並べていない部分を、ここで並べさせない（重くしないため）
    NSRange glyphs = [layoutManager glyphRangeForBoundingRectWithoutAdditionalLayout:visible inTextContainer:container];
    return [layoutManager characterRangeForGlyphRange:glyphs actualGlyphRange:NULL];
}

- (void)refresh
{
    focusRange = NSMakeRange(NSNotFound, 0);   // 前回と同じでも付け直させる
    [self update];
}

- (void)update
{
    if (textView == nil) {
        return;
    }
    if (mode == AW_FOCUS_NONE) {
        [self clear];
        focusRange = NSMakeRange(NSNotFound, 0);
        return;
    }
    NSTimeInterval start = [NSDate timeIntervalSinceReferenceDate];
    NSLayoutManager *layoutManager = [textView layoutManager];
    NSString *string = [[textView textStorage] string];
    unsigned int length = [string length];
    NSRange focus = [[self class] focusRangeInString:string selection:[textView selectedRange] mode:mode];
    NSRange visible = [self visibleCharacterRange];
    if (NSEqualRanges(focus, focusRange) && NSEqualRanges(visible, appliedRange)) {
        return;   // 何も変わっていない（スクロールが少しだけのときなど）
    }

    // 前に付けた範囲と、今見えている範囲の両方から色を消してから付け直す
    // （字を書き足すと前に付けた色も一緒にずれるので、今見えている範囲からも消す）
    NSRange both = (appliedRange.length > 0) ? NSUnionRange(appliedRange, visible) : visible;
    both = NSIntersectionRange(both, NSMakeRange(0, length));
    if (both.length > 0) {
        [layoutManager removeTemporaryAttribute:NSForegroundColorAttributeName forCharacterRange:both];
    }
    appliedRange = NSMakeRange(0, 0);
    if (visible.length == 0) {
        focusRange = focus;
        return;
    }

    // 薄い字の色：本文の字の色を紙の色に 6 割寄せたもの
    NSColor *text = [AWDocument textColor];
    NSColor *dim = [text blendedColorWithFraction:0.6 ofColor:[AWDocument paperColor]];
    if (dim == nil) {
        dim = [NSColor grayColor];
    }
    NSDictionary *attributes = [NSDictionary dictionaryWithObject:dim forKey:NSForegroundColorAttributeName];

    // 見えている範囲のうち、濃くする文より前と後ろに薄い色を付ける
    unsigned int visibleEnd = NSMaxRange(visible);
    unsigned int focusStart = MAX(focus.location, visible.location);
    unsigned int focusEnd = MIN(NSMaxRange(focus), visibleEnd);
    if (focus.location >= visibleEnd || NSMaxRange(focus) <= visible.location) {
        [layoutManager addTemporaryAttributes:attributes forCharacterRange:visible];   // 濃くする文は見えていない
    } else {
        if (focusStart > visible.location) {
            [layoutManager addTemporaryAttributes:attributes
                                forCharacterRange:NSMakeRange(visible.location, focusStart - visible.location)];
        }
        if (focusEnd < visibleEnd) {
            [layoutManager addTemporaryAttributes:attributes
                                forCharacterRange:NSMakeRange(focusEnd, visibleEnd - focusEnd)];
        }
    }
    appliedRange = visible;
    focusRange = focus;

    // 速度の確認用：打つたびに呼ばれるので、遅いときだけ記録に出す
    NSTimeInterval spent = [NSDate timeIntervalSinceReferenceDate] - start;
    if (spent > 0.02) {
        NSLog(@"[AW] focus slow: %.3f sec (visible %u chars)", spent, (unsigned int)visible.length);
    }
}

@end
