// AWTextView.m

#import "AWTextView.h"
#import "AWCommon.h"

@interface AWTextView (Private)
- (void)drawGridInRect:(NSRect)rect;
- (void)updatePaper;
- (void)redrawThinText;
@end

@implementation AWTextView

- (void)dealloc
{
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    [gridColor release];
    [super dealloc];
}

- (void)setGridColor:(NSColor *)color
{
    [color retain];
    [gridColor release];
    gridColor = color;
    usesPaper = YES;
    [self updatePaper];
    [self setNeedsDisplay:YES];
}

- (float)bottomPadding
{
    return bottomPadding;
}

- (void)setBottomPadding:(float)padding
{
    padding = floor(MAX(0.0f, padding));
    if (padding == bottomPadding) {
        return;
    }
    bottomPadding = padding;
    [self sizeToFit];   // 高さを計算し直させる（下の setConstrainedFrameSize: で余白が足される）
}

// NSTextView が、字の量に合わせて自分の高さを決めるときに呼ぶ。下の余白の分だけ高くする
- (void)setConstrainedFrameSize:(NSSize)desiredSize
{
    if (bottomPadding > 0 && !vertical) {
        desiredSize.height += bottomPadding;
    }
    [super setConstrainedFrameSize:desiredSize];
}

#pragma mark 縦書き（10.7 以降）

// NSTextView の setLayoutOrientation: は 10.7 から。Tiger 用の部品（10.4 SDK）には宣言が無いので、
// 「この命令があるか」を確かめてから、名前で呼ぶ（引数が数なので NSInvocation を使う）
+ (BOOL)canWriteVertically
{
    return [NSTextView instancesRespondToSelector:@selector(setLayoutOrientation:)];
}

- (void)setWritesVertically:(BOOL)flag
{
    if (flag == vertical || ![[self class] canWriteVertically]) {
        return;
    }
    SEL selector = @selector(setLayoutOrientation:);
    NSInteger orientation = flag ? 1 : 0;   // 1 が縦書き（NSTextLayoutOrientationVertical）、0 が横書き
    NSInvocation *invocation = [NSInvocation invocationWithMethodSignature:[self methodSignatureForSelector:selector]];
    [invocation setSelector:selector];
    [invocation setArgument:&orientation atIndex:2];
    [invocation invokeWithTarget:self];
    vertical = flag;
    [self setNeedsDisplay:YES];
}

- (BOOL)writesVertically
{
    return vertical;
}

- (void)setThinText:(BOOL)flag
{
    if (thinText != flag) {
        thinText = flag;
        [self updatePaper];
        [self setNeedsDisplay:YES];
    }
}

// ウインドウに置かれたとき（開いたとき・集中モードへ移ったとき）。
// ウインドウが出てすぐの 1 回目の描画だけは、細く描いても太く出てしまう（Tiger で 2026-12-05 に確かめた。
// 2 回目からは細く出る）ので、少し待ってから全体を描き直す
- (void)viewDidMoveToWindow
{
    [super viewDidMoveToWindow];
    if ([self window] != nil) {
        [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(redrawThinText) object:nil];
        [self performSelector:@selector(redrawThinText) withObject:nil afterDelay:0.3];
    }
}

- (void)redrawThinText
{
    if (thinText) {
        [self setNeedsDisplay:YES];
    }
}

// 紙の色を誰が塗るか決める。マス目があるときや、字を細く描くときは、この部品が自分で塗る。
// （NSTextView に塗らせるとマス目が消える。また NSTextView は、背景を塗るときは「なめらか表示」を
//   自分で入れ直してしまうらしく、夜に字が太って見えた（2026-12-05、字のふちの色づきで確かめた））
- (void)updatePaper
{
    if (usesPaper) {
        [self setDrawsBackground:(gridColor == nil && !thinText)];
    }
}

// 背景を自分で塗るときも「すき間なく塗る部品」と伝え、後ろの部品を描かせない（そのほうが速い）。
// ただし文字を描いている最中は名乗らない（名乗ると NSTextView が「なめらか表示」を入れ直す）
- (BOOL)isOpaque
{
    if (drawingText) {
        return NO;
    }
    if (usesPaper && (gridColor != nil || thinText)) {
        return YES;
    }
    return [super isOpaque];
}

// 紙の色を塗り、マス目を描いてから、文字を描く（文字は NSTextView に任せる）
- (void)drawRect:(NSRect)rect
{
    if (usesPaper && (gridColor != nil || thinText)) {
        [[self backgroundColor] set];
        NSRectFill(rect);
        if (gridColor != nil) {
            [self drawGridInRect:rect];
        }
    }
    if (thinText) {
        // なめらか表示（ふちのふくらみ）だけやめる。ふちのぼかし（アンチエイリアス）は残すのでギザギザにはならない
        CGContextRef context = (CGContextRef)[[NSGraphicsContext currentContext] graphicsPort];
        CGContextSaveGState(context);
        CGContextSetShouldSmoothFonts(context, false);
        drawingText = YES;
        [super drawRect:rect];
        drawingText = NO;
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
