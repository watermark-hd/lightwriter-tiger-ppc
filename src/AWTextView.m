// AWTextView.m

#import "AWTextView.h"

@interface AWTextView (Private)
- (void)drawGridInRect:(NSRect)rect;
@end

@implementation AWTextView

- (void)dealloc
{
    [gridColor release];
    [super dealloc];
}

- (void)setGridColor:(NSColor *)color
{
    [color retain];
    [gridColor release];
    gridColor = color;
    // マス目があるときは、背景（紙の色）もこの部品で描く（NSTextView に塗らせるとマス目が消えるため）
    [self setDrawsBackground:(gridColor == nil)];
    [self setNeedsDisplay:YES];
}

- (void)setThinText:(BOOL)flag
{
    if (thinText != flag) {
        thinText = flag;
        [self setNeedsDisplay:YES];
    }
}

// 背景を自分で塗るときも「すき間なく塗る部品」と伝え、後ろの部品を描かせない（そのほうが速い）
- (BOOL)isOpaque
{
    return (gridColor != nil) ? YES : [super isOpaque];
}

// 紙の色を塗り、マス目を描いてから、文字を描く（文字は NSTextView に任せる）
- (void)drawRect:(NSRect)rect
{
    if (gridColor != nil) {
        [[self backgroundColor] set];
        NSRectFill(rect);
        [self drawGridInRect:rect];
    }
    if (thinText) {
        // なめらか表示（ふちのふくらみ）だけやめる。ふちのぼかし（アンチエイリアス）は残すのでギザギザにはならない
        CGContextRef context = (CGContextRef)[[NSGraphicsContext currentContext] graphicsPort];
        CGContextSaveGState(context);
        CGContextSetShouldSmoothFonts(context, false);
        [super drawRect:rect];
        CGContextRestoreGState(context);
    } else {
        [super drawRect:rect];
    }
}

- (void)drawGridInRect:(NSRect)rect
{
    NSLayoutManager *layoutManager = [self layoutManager];
    NSTextContainer *container = [self textContainer];
    // 字の大きさと行間は、本文の最初の字の書式から取る（入力中の書式は、まだ空のことがあるため）
    NSTextStorage *storage = [self textStorage];
    NSDictionary *attributes = ([storage length] > 0) ? [storage attributesAtIndex:0 effectiveRange:NULL]
                                                     : [self typingAttributes];
    NSFont *font = [attributes objectForKey:NSFontAttributeName];
    if (font == nil) {
        font = [self font];
    }
    if (font == nil || layoutManager == nil || container == nil) {
        return;
    }
    float size = [font pointSize];
    if (size < 4.0) {
        return;
    }
    // 字間（字の右にあくすき間）。マスは「字＋字間」の幅で、字間の半分だけ左にずらす
    // 字間 0 のときは値そのものが無い。無いものに floatValue を尋ねると、PowerPC では答えがでたらめになるので確かめる
    NSNumber *kernValue = [attributes objectForKey:NSKernAttributeName];
    float kern = (kernValue != nil) ? [kernValue floatValue] : 0.0f;

    // 1 行の高さ（行間を含む）と、行の上から文字の並ぶ線（ベースライン）までの距離。
    // 1 行目を並べた結果を使う（1 行目だけなら並べるのは一瞬）
    float lineHeight, baseline;
    if ([layoutManager numberOfGlyphs] > 0) {
        NSRect fragment = [layoutManager lineFragmentRectForGlyphAtIndex:0 effectiveRange:NULL];
        lineHeight = fragment.size.height;
        baseline = [layoutManager locationForGlyphAtIndex:0].y;
    } else {
        NSParagraphStyle *style = [attributes objectForKey:NSParagraphStyleAttributeName];
        lineHeight = [layoutManager defaultLineHeightForFont:font] + (style != nil ? [style lineSpacing] : 0);
        baseline = [font ascender];
    }
    if (lineHeight < size + kern) {
        return;
    }

    // マス目の左上と、1 行のマスの数
    NSPoint origin = [self textContainerOrigin];
    float padding = [container lineFragmentPadding];
    float cell = size + kern;
    float left = floor(origin.x + padding - kern / 2);
    float usable = [container containerSize].width - padding * 2;
    int columns = (int)floor(usable / cell);
    if (columns <= 0) {
        return;
    }
    float width = columns * cell;
    // 漢字・かなの字の枠（全角の四角）は、ベースラインの 0.88 字上から 0.12 字下まで。
    // 字間があるときは、その分マスを上下にも広げて正方形にし、字がマスの真ん中に来るようにする
    float cellTop = baseline - size * 0.88f - kern / 2;

    // 見えている部分にかかる行だけ描く
    int first = (int)floor((NSMinY(rect) - origin.y) / lineHeight);
    int last = (int)ceil((NSMaxY(rect) - origin.y) / lineHeight);
    if (first < 0) {
        first = 0;
    }
    if (last < first) {
        return;
    }

    // 細い四角（線）をまとめて一度に塗る
    int perRow = columns + 3;
    int capacity = (last - first + 1) * perRow;
    NSRect *lines = (NSRect *)malloc(sizeof(NSRect) * capacity);
    if (lines == NULL) {
        return;
    }
    int n = 0, row, j;
    for (row = first; row <= last; row++) {
        float top = floor(origin.y + row * lineHeight + cellTop);
        lines[n++] = NSMakeRect(left, top, width + 1, 1);          // 上の線
        lines[n++] = NSMakeRect(left, top + cell, width + 1, 1);   // 下の線
        for (j = 0; j <= columns; j++) {
            lines[n++] = NSMakeRect(floor(left + j * cell), top, 1, cell);   // 縦の線
        }
    }
    [gridColor set];
    NSRectFillList(lines, n);
    free(lines);
}

@end
