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
    float fromRight = [self distanceFromVisibleRightEdge];   // 縦書きで、並べた分だけ幅が伸びても見ている場所を保つ
    [super setConstrainedFrameSize:desiredSize];
    [self keepDistanceFromRightEdge:fromRight];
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
    vertical = flag;   // 切り替えの最中にも textContainerOrigin が呼ばれるので、先に印を付けておく
    // setLayoutOrientation: は中で全文を並べてしまう（High Sierra の Core 2 Duo で 2 秒あまり。2026-12-18）。
    // 切り替えの間だけ本文を外し、空の状態で切り替えてから付け直す。並べるのは、あとで見える所だけになる
    NSLayoutManager *layoutManager = [self layoutManager];
    NSTextStorage *storage = [[layoutManager textStorage] retain];
    NSRange selection = [self selectedRange];
    [storage removeLayoutManager:layoutManager];
    [invocation invokeWithTarget:self];
    [storage addLayoutManager:layoutManager];
    [storage release];
    if (NSMaxRange(selection) <= [[self textStorage] length]) {
        [self setSelectedRange:selection];
    }
    [self setNeedsDisplay:YES];
}

- (BOOL)writesVertically
{
    return vertical;
}

// 縦書きでは本文が右から始まるので、並べた分だけ本文欄の幅が伸びると、見ている場所が左右にずれる。
// 右の端からの距離を保つように枠を動かし、見ている場所を変えない（縦書きで「裏で並べ続ける」をやめたため。2026-12-18）
- (void)setFrameSize:(NSSize)size
{
    float fromRight = [self distanceFromVisibleRightEdge];
    [super setFrameSize:size];
    [self keepDistanceFromRightEdge:fromRight];
}

// 見ている右の端から、本文欄の右の端までの距離（縦書きでないときは -1）
- (float)distanceFromVisibleRightEdge
{
    NSClipView *clip = (NSClipView *)[self superview];
    if (!vertical || ![clip isKindOfClass:[NSClipView class]]) {
        return -1;
    }
    return NSWidth([self frame]) - NSMaxX([clip bounds]);
}

- (void)keepDistanceFromRightEdge:(float)fromRight
{
    NSClipView *clip = (NSClipView *)[self superview];
    if (fromRight < 0 || !vertical || ![clip isKindOfClass:[NSClipView class]]) {
        return;
    }
    float visibleWidth = NSWidth([clip bounds]);
    float x = NSWidth([self frame]) - fromRight - visibleWidth;
    x = MIN(MAX(0, NSWidth([self frame]) - visibleWidth), MAX(0, x));
    if (fabs(x - [clip bounds].origin.x) > 0.5) {
        [clip scrollToPoint:NSMakePoint(x, [clip bounds].origin.y)];
        if ([[clip superview] isKindOfClass:[NSScrollView class]]) {
            [(NSScrollView *)[clip superview] reflectScrolledClipView:clip];
        }
    }
}

- (void)setClickTarget:(id)target action:(SEL)action
{
    clickTarget = target;
    clickAction = action;
}

// NSTextView の mouseDown: は、ボタンを離すまで戻ってこない。戻ったあとで、ただのクリックだったか確かめる
- (void)mouseDown:(NSEvent *)event
{
    [super mouseDown:event];
    if (clickTarget != nil && [event clickCount] == 1 && [self selectedRange].length == 0
        && ![self hasMarkedText]) {
        [clickTarget performSelector:clickAction withObject:self];
    }
}

// 本文の始まりの位置（余白の分だけずらす）。
// 縦書きの NSTextView はこれを尋ねられるたびに全文の大きさを測り直し、10 万字を毎回並べ直していた
// （1 字打つたびに数秒。2026-12-18、High Sierra の Core 2 Duo で開発者が気づき、手元で原因を確かめた）。
// 縦書きでも答えは余白の大きさと同じなので、ここで答えて並べ直しをさせない
- (NSPoint)textContainerOrigin
{
    if (vertical) {
        NSSize inset = [self textContainerInset];
        return NSMakePoint(inset.width, inset.height);
    }
    return [super textContainerOrigin];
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
    if (vertical) {
        // 縦書きでは、見えている部分（と少しの余分）だけを描く。
        // High Sierra では本文欄がレイヤーで描かれ、1 字打つたびに見えない部分まで描こうとして、
        // そのために 10 万字近くを並べ直していた（1 字に約 2 秒。2026-12-18 に High Sierra で確かめた）。
        // 見えていなかった部分は、スクロールしたときに描き直させる（AWWindowController の textDidScroll:）
        NSRect visible = NSInsetRect([self visibleRect], 0, -NSHeight([self visibleRect]) * 0.25f);
        rect = NSIntersectionRect(rect, visible);
        if (NSIsEmptyRect(rect)) {
            return;
        }
        NSRectClip(rect);   // NSTextView が rect の外まで描こうとしないように
    }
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

#pragma mark - 本文欄のスクロールビュー

@implementation AWTextScrollView

- (void)setSideMargin:(float)margin
{
    if (fabs(margin - sideMargin) < 0.1) {
        return;
    }
    sideMargin = margin;
    [self tile];
    [self setNeedsDisplay:YES];
}

- (float)sideMargin
{
    return sideMargin;
}

// 部品（中身の枠・スクロールバー）の配置。中身の枠だけ左右を sideMargin ずつ狭める（スクロールバーはそのまま）
- (void)tile
{
    [super tile];
    if (sideMargin > 0) {
        NSClipView *clip = [self contentView];
        NSRect frame = [clip frame];
        float margin = MIN(sideMargin, floor((NSWidth(frame) - 100.0f) / 2));
        if (margin > 0) {
            frame.origin.x += margin;
            frame.size.width -= margin * 2;
            [clip setFrame:frame];
        }
    }
}

// 余白の部分を本文と同じ紙の色で塗る。
// スクロールビューは自分の地を白で塗るので、先に任せてから、左右の余白だけを塗り直す
- (void)drawRect:(NSRect)rect
{
    [super drawRect:rect];
    id document = [self documentView];
    if (sideMargin > 0 && [document respondsToSelector:@selector(backgroundColor)]) {
        NSRect clipFrame = [[self contentView] frame];
        NSRect bounds = [self bounds];
        NSRect left = NSMakeRect(NSMinX(bounds), NSMinY(clipFrame),
                                 NSMinX(clipFrame) - NSMinX(bounds), NSHeight(clipFrame));
        NSRect right = NSMakeRect(NSMaxX(clipFrame), NSMinY(clipFrame),
                                  NSMaxX(bounds) - NSMaxX(clipFrame), NSHeight(clipFrame));
        [[document backgroundColor] set];
        NSRectFill(NSIntersectionRect(rect, left));
        NSRectFill(NSIntersectionRect(rect, right));
    }
}

@end
