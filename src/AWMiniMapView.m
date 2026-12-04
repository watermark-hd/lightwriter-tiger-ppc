// AWMiniMapView.m

#import "AWMiniMapView.h"

#define AW_MINIMAP_MARGIN   6.0    // 下と左右の余白
#define AW_MINIMAP_TOP      20.0   // 上の余白（閉じる ▶ を置く）
#define AW_MINIMAP_MAX_STEP 2.0    // 1 行の高さの上限（短い原稿が間延びしないように）
#define AW_MINIMAP_CHARS    40     // 1 行の字数（ページ数の数え方と同じ）
#define AW_MINIMAP_PAGE_LINES 30   // 1 ページの行数（下の欄のページ数と同じ）
#define AW_MINIMAP_NUMBERS  22.0   // 左のページ番号の欄の幅

@interface AWMiniMapView (Private)
- (float)lineStep;
- (NSColor *)groundColor;
- (void)drawCache;
- (unsigned int)lineAtPoint:(NSPoint)point;
@end

@implementation AWMiniMapView

- (id)initWithFrame:(NSRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil) {
        paperColor = [[NSColor whiteColor] retain];
    }
    return self;
}

- (void)dealloc
{
    [entries release];
    [cache release];
    [paperColor release];
    [super dealloc];
}

- (BOOL)isFlipped
{
    return YES;   // 上が 0（原稿の頭が上）
}

- (BOOL)isOpaque
{
    return YES;
}

// メタル調のウインドウでも、ここをつまんだときにウインドウが動かないようにする
- (BOOL)mouseDownCanMoveWindow
{
    return NO;
}

- (void)setDelegate:(id)aDelegate
{
    delegate = aDelegate;
}

- (void)setEntries:(NSData *)data totalLines:(unsigned int)lines
{
    [data retain];
    [entries release];
    entries = data;
    totalLines = lines;
    [cache release];
    cache = nil;
    [self setNeedsDisplay:YES];
}

- (void)setVisibleFirst:(unsigned int)first last:(unsigned int)last
{
    if (first != visibleFirst || last != visibleLast) {
        visibleFirst = first;
        visibleLast = last;
        [self setNeedsDisplay:YES];
    }
}

- (void)setPaperColor:(NSColor *)color night:(BOOL)isNight
{
    [color retain];
    [paperColor release];
    paperColor = color;
    night = isNight;
    [cache release];
    cache = nil;
    [self setNeedsDisplay:YES];
}

// 大きさが変わったら、帯の絵を描き直す
- (void)setFrameSize:(NSSize)size
{
    if (!NSEqualSizes(size, [self frame].size)) {
        [cache release];
        cache = nil;
    }
    [super setFrameSize:size];
}

// 1 行分の高さ（ピクセル。1 より小さいこともある）
- (float)lineStep
{
    float height = [self bounds].size.height - AW_MINIMAP_TOP - AW_MINIMAP_MARGIN;
    if (totalLines == 0 || height <= 0) {
        return AW_MINIMAP_MAX_STEP;
    }
    return MIN(AW_MINIMAP_MAX_STEP, height / totalLines);
}

// 地の色：紙の色そのまま（白い紙なら白）
- (NSColor *)groundColor
{
    return [paperColor colorUsingColorSpaceName:NSCalibratedRGBColorSpace];
}

// 帯の絵を画像に描いておく
- (void)drawCache
{
    NSSize size = [self bounds].size;
    if (size.width < 1 || size.height < 1) {
        return;
    }
    [cache release];
    cache = [[NSImage alloc] initWithSize:size];
    [cache lockFocus];
    // 画像は上下ふつうの向きのまま、中の座標だけ「上が 0」にする
    // （画像を setFlipped にすると、上から数える部品に貼ったときに Tiger では上下が二重に反転するため）
    NSAffineTransform *flip = [NSAffineTransform transform];
    [flip translateXBy:0 yBy:size.height];
    [flip scaleXBy:1 yBy:-1];
    [flip concat];

    NSColor *ground = [self groundColor];
    [ground set];
    NSRectFill(NSMakeRect(0, 0, size.width, size.height));
    // 左の境目の線
    [[ground blendedColorWithFraction:0.15 ofColor:(night ? [NSColor whiteColor] : [NSColor blackColor])] set];
    NSRectFill(NSMakeRect(0, 0, 1, size.height));

    unsigned int count = [entries length] / sizeof(AWMiniMapEntry);
    if (count > 0) {
        const AWMiniMapEntry *list = (const AWMiniMapEntry *)[entries bytes];
        float step = [self lineStep];
        float left = AW_MINIMAP_NUMBERS + 2;   // 左はページ番号の欄
        float width = size.width - left - AW_MINIMAP_MARGIN;
        NSColor *textColor = night ? [NSColor whiteColor] : [NSColor blackColor];
        // 本文の帯はごく薄く（長い原稿では帯が重なって面に見えるため）、見出しは細い黒線（夜は生成り）
        NSColor *bodyColor = [ground blendedColorWithFraction:(night ? 0.12 : 0.08) ofColor:textColor];
        NSColor *headColor = night ? [NSColor colorWithCalibratedRed:0.905 green:0.880 blue:0.800 alpha:1.0]
                                   : [NSColor colorWithCalibratedWhite:0.10 alpha:1.0];

        // 本文の帯（まとめて一度に塗る）
        NSRect *rects = (NSRect *)malloc(sizeof(NSRect) * count);
        unsigned int n = 0, i;
        if (rects != NULL) {
            for (i = 0; i < count; i++) {
                const AWMiniMapEntry *e = &list[i];
                if (e->chars == 0 || e->level > 0) {
                    continue;   // 空行は地のまま。見出しはあとで青く描く
                }
                float y = AW_MINIMAP_TOP + e->linesBefore * step;
                float h = e->lineCount * step;
                if (step >= 1.0) {
                    h = MAX(1.0, h - step * 0.3);   // 行に余裕があるときは、段落の間を少しあける
                }
                float w = (e->lineCount == 1) ? MAX(3.0, width * MIN(e->chars, AW_MINIMAP_CHARS) / AW_MINIMAP_CHARS)
                                              : width;
                rects[n++] = NSMakeRect(left, y, w, MAX(h, 0.5));
            }
            [bodyColor set];
            NSRectFillListUsingOperation(rects, n, NSCompositeSourceOver);
            free(rects);
        }

        // 見出し：細い 1 本の線。大見出しは幅いっぱい・濃く、小見出しほど短く・薄く
        for (i = 0; i < count; i++) {
            const AWMiniMapEntry *e = &list[i];
            if (e->level == 0) {
                continue;
            }
            float y = floor(AW_MINIMAP_TOP + e->linesBefore * step);
            float w = (e->level == 1) ? width : width * ((e->level == 2) ? 0.7 : 0.45);
            NSColor *color = (e->level == 1) ? headColor
                                             : [headColor blendedColorWithFraction:((e->level == 2) ? 0.30 : 0.50)
                                                                           ofColor:ground];
            [color set];
            NSRectFill(NSMakeRect(left, y, w, 1));
        }
    }
    [cache unlockFocus];
}

- (void)drawRect:(NSRect)rect
{
    if (cache == nil) {
        [self drawCache];
    }
    NSRect bounds = [self bounds];
    // 上下ふつうの向きの画像を、左下を合わせて貼る（compositeToPoint: は部品の上下の向きに左右されない）
    [cache compositeToPoint:NSMakePoint(0, bounds.size.height) operation:NSCompositeCopy];

    // ページ番号：ページの境目に小さな目盛りと番号。詰まりすぎないように 1・2・5・10… ページおきに間引く
    // （文字は画像に入れず、ここで直接描く。十数個だけなので軽い）
    if (totalLines > 0) {
        float step = [self lineStep];
        float pageStep = step * AW_MINIMAP_PAGE_LINES;
        unsigned int pages = (totalLines + AW_MINIMAP_PAGE_LINES - 1) / AW_MINIMAP_PAGE_LINES;
        static const unsigned int kEvery[] = { 1, 2, 5, 10, 20, 50, 100, 200, 500 };
        unsigned int every = 1000, k;
        for (k = 0; k < sizeof(kEvery) / sizeof(kEvery[0]); k++) {
            if (kEvery[k] * pageStep >= 13.0) {
                every = kEvery[k];
                break;
            }
        }
        NSColor *ground = [self groundColor];
        NSColor *ink = night ? [NSColor whiteColor] : [NSColor blackColor];
        NSDictionary *numberAttributes = [NSDictionary dictionaryWithObjectsAndKeys:
                                             [NSFont systemFontOfSize:8.0], NSFontAttributeName,
                                             [ground blendedColorWithFraction:0.55 ofColor:ink], NSForegroundColorAttributeName,
                                             nil];
        NSColor *tickColor = [ground blendedColorWithFraction:0.35 ofColor:ink];
        unsigned int page;
        for (page = 1; page <= pages; page = (page == 1 && every > 1) ? every : page + every) {
            float y = floor(AW_MINIMAP_TOP + (page - 1) * pageStep);
            [tickColor set];
            NSRectFill(NSMakeRect(AW_MINIMAP_NUMBERS - 4, y, 4, 1));   // 目盛り
            NSString *label = [NSString stringWithFormat:@"%u", page];
            NSSize labelSize = [label sizeWithAttributes:numberAttributes];
            [label drawAtPoint:NSMakePoint(AW_MINIMAP_NUMBERS - 6 - labelSize.width, y - 5)
                withAttributes:numberAttributes];
        }
    }

    // いま本文に見えている範囲の枠
    if (totalLines > 0 && visibleLast >= visibleFirst) {
        float step = [self lineStep];
        float y = floor(AW_MINIMAP_TOP + visibleFirst * step);
        float h = MAX(6.0, ceil((visibleLast - visibleFirst + 1) * step));
        NSRect frame = NSMakeRect(2, y - 1, bounds.size.width - 3, h + 2);
        [[NSColor colorWithCalibratedWhite:(night ? 1.0 : 0.0) alpha:0.10] set];
        NSRectFillUsingOperation(frame, NSCompositeSourceOver);
        [[NSColor colorWithCalibratedWhite:(night ? 1.0 : 0.0) alpha:0.25] set];
        NSFrameRectWithWidthUsingOperation(frame, 1.0, NSCompositeSourceOver);
    }

    // 右上の「閉じる」▶
    NSBezierPath *triangle = [NSBezierPath bezierPath];
    float cx = bounds.size.width - 12, cy = 10;
    [triangle moveToPoint:NSMakePoint(cx - 3, cy - 5)];
    [triangle lineToPoint:NSMakePoint(cx + 4, cy)];
    [triangle lineToPoint:NSMakePoint(cx - 3, cy + 5)];
    [triangle closePath];
    [[NSColor colorWithCalibratedWhite:(night ? 0.75 : 0.40) alpha:1.0] set];
    [triangle fill];
}

#pragma mark クリック・ドラッグ

- (unsigned int)lineAtPoint:(NSPoint)point
{
    float step = [self lineStep];
    float y = point.y - AW_MINIMAP_TOP;
    if (y <= 0 || totalLines == 0) {
        return 0;
    }
    unsigned int line = (unsigned int)(y / step);
    return MIN(line, totalLines - 1);
}

- (void)mouseDown:(NSEvent *)event
{
    // 上の余白（▶ のある段）を押したら閉じる
    NSPoint first = [self convertPoint:[event locationInWindow] fromView:nil];
    if (first.y < AW_MINIMAP_TOP - 2) {
        if ([delegate respondsToSelector:@selector(toggleMiniMap:)]) {
            [delegate toggleMiniMap:self];
        }
        return;
    }
    // ボタンを離すまで、マウスの位置に合わせて本文をスクロールし続ける
    while (YES) {
        NSPoint point = [self convertPoint:[event locationInWindow] fromView:nil];
        if ([delegate respondsToSelector:@selector(miniMapView:scrollToLine:)]) {
            [delegate miniMapView:self scrollToLine:[self lineAtPoint:point]];
        }
        event = [[self window] nextEventMatchingMask:(NSLeftMouseDraggedMask | NSLeftMouseUpMask)];
        if ([event type] == NSLeftMouseUp) {
            break;
        }
    }
}

@end
