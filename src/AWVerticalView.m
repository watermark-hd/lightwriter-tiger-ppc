// AWVerticalView.m

#import "AWVerticalView.h"
#import "AWOutlineParser.h"
#import "AWDocxExporter.h"
#import "AWDocument.h"
#import "AWCommon.h"
#import "AWRuby.h"

#define AW_V_PITCH      1.8f    // 行と行の間隔（字の大きさの何倍か。すき間にルビが入る）
#define AW_V_MARGIN_X   36.0f   // 左右の余白
#define AW_V_MARGIN_TOP 36.0f   // 上の余白
#define AW_V_MARGIN_BOTTOM 44.0f  // 下の余白（ページ番号を置く）
#define AW_V_HEAD_INDENT 3      // 見出しを下げる字数

// 1 字分の置き場所
enum {
    AWVRotate  = 1,   // 90 度回す（ー・かっこ・……など）
    AWVPunct   = 2,   // 右上に寄せる（、。）
    AWVSmall   = 4,   // 少し右上に寄せる（小さい ゃ っ など）
    AWVHeading = 8    // 見出しの字
};
typedef struct {
    unichar chars[2];       // 字（絵文字などは 2 つで 1 字）
    unsigned char length;
    unsigned char flags;
    unsigned short col;     // ページの右から何行目か
    unsigned short row;     // 上から何字目か（rows ちょうどはぶら下げ）
    unsigned int source;    // 原稿の何文字目か（ページを探すのに使う）
} AWVerticalCell;

// 字の一覧（調べるたびに文字列を作らないよう、unichar の配列で持つ）
typedef struct {
    unichar chars[64];
    unsigned int count;
} AWVCharSet;

static AWVCharSet AWVMakeCharSet(NSString *list)
{
    AWVCharSet set;
    set.count = MIN([list length], (unsigned int)64);
    [list getCharacters:set.chars range:NSMakeRange(0, set.count)];
    return set;
}

static BOOL AWVCharIn(unichar ch, const AWVCharSet *set)
{
    unsigned int i;
    for (i = 0; i < set->count; i++) {
        if (set->chars[i] == ch) {
            return YES;
        }
    }
    return NO;
}

@interface AWVerticalView (Private)
- (void)layoutIfNeeded;
- (void)layoutText;
- (void)newPage;
- (unsigned int)pageForLocation:(unsigned int)location;
- (unsigned int)startOfPage:(unsigned int)page;
- (void)goToPage:(int)page;
- (float)columnCenter:(int)col;
- (float)gridTop;
- (void)drawPageInRect:(NSRect)rect;
- (void)drawTurnMarksWithColor:(NSColor *)color;
@end

@implementation AWVerticalView

- (id)initWithFrame:(NSRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil) {
        cells = [[NSMutableData alloc] init];
        pageStarts = [[NSMutableData alloc] init];
        rubies = [[NSMutableArray alloc] init];
    }
    return self;
}

- (void)dealloc
{
    [text release];
    [cells release];
    [pageStarts release];
    [rubies release];
    [font release];
    [headingFont release];
    [super dealloc];
}

- (BOOL)isFlipped
{
    return YES;   // 上から下へ並べるので、y=0 を上にする
}

- (BOOL)isOpaque
{
    return YES;
}

- (BOOL)acceptsFirstResponder
{
    return YES;   // ← → などのキーを受け取る
}

// メタル調のウインドウでも、ここをクリックしたときにウインドウが動かないようにする
- (BOOL)mouseDownCanMoveWindow
{
    return NO;
}

- (void)setDelegate:(id)aDelegate
{
    delegate = aDelegate;
}

- (void)setText:(NSString *)aText location:(unsigned int)location
{
    [text release];
    text = [aText copy];
    wantedLocation = location;
    laidOutSize = NSZeroSize;   // 次に描くときに並べ直す
    [self setNeedsDisplay:YES];
}

- (void)showPageForLocation:(unsigned int)location
{
    wantedLocation = location;
    if (NSEqualSizes(laidOutSize, [self bounds].size)) {
        currentPage = [self pageForLocation:location];
    }
    [self setNeedsDisplay:YES];
}

- (unsigned int)currentLocation
{
    [self layoutIfNeeded];
    if (cellCount == 0) {
        return 0;
    }
    unsigned int index = MIN([self startOfPage:currentPage], cellCount - 1);
    return ((const AWVerticalCell *)[cells bytes])[index].source;
}

#pragma mark 並べる

- (unsigned int)startOfPage:(unsigned int)page
{
    if (page >= pageCount) {
        return cellCount;
    }
    return ((const unsigned int *)[pageStarts bytes])[page];
}

// location 文字目を含むページ。見出しの記号（# など）や空行のように並べていない字のときは、
// そのあとで最初に並べた字のページにする（見出し一覧から「# 」の前の位置が来ても、見出しのページを開くため）
- (unsigned int)pageForLocation:(unsigned int)location
{
    if (pageCount == 0 || cellCount == 0) {
        return 0;
    }
    const AWVerticalCell *list = (const AWVerticalCell *)[cells bytes];
    // source が location 以上の、最初の字を半分ずつ絞り込んで探す（source は前から順に増えていく）
    unsigned int lowCell = 0, highCell = cellCount - 1;
    while (lowCell < highCell) {
        unsigned int mid = (lowCell + highCell) / 2;
        if (list[mid].source < location) {
            lowCell = mid + 1;
        } else {
            highCell = mid;
        }
    }
    // その字を含むページ（最初の字の番号が lowCell 以下の、いちばん後ろのページ）
    unsigned int low = 0, high = pageCount - 1;
    while (low < high) {
        unsigned int mid = (low + high + 1) / 2;
        if ([self startOfPage:mid] <= lowCell) {
            low = mid;
        } else {
            high = mid - 1;
        }
    }
    return low;
}

// 画面の大きさが変わっていたら並べ直す（つまんで大きさを変えている途中は並べ直さない）
- (void)layoutIfNeeded
{
    NSSize size = [self bounds].size;
    if (NSEqualSizes(size, laidOutSize) || text == nil) {
        return;
    }
    if (laidOutSize.width > 0 && [self inLiveResize]) {
        return;
    }
    if (laidOutSize.width > 0 && cellCount > 0) {
        wantedLocation = [self currentLocation];   // 並べ直しても、読んでいた所を開く
    }
    laidOutSize = size;
    NSTimeInterval start = AWNow();
    [self layoutText];
    currentPage = [self pageForLocation:wantedLocation];
    NSLog(@"[AW] vertical layout: %.3f sec (%u pages, %d x %d)", AWNow() - start, pageCount, columns, rows);
}

- (void)viewDidEndLiveResize
{
    [super viewDidEndLiveResize];
    [self setNeedsDisplay:YES];   // 大きさを決め終えたら並べ直す
}

- (void)newPage
{
    [pageStarts appendBytes:&cellCount length:sizeof(cellCount)];
    pageCount++;
}

- (void)layoutText
{
    // 字の大きさは環境設定の文字の大きさ（本文の字と同じ大きさで読む）
    NSFont *bodyFont = [[AWDocument defaultTextAttributes] objectForKey:NSFontAttributeName];
    cell = (bodyFont != nil) ? [bodyFont pointSize] : 14.0f;
    cell = MAX(9.0f, cell);
    pitch = floorf(cell * AW_V_PITCH);
    NSString *bodyName = [bodyFont fontName];
    [font release];
    font = [[NSFont fontWithName:(bodyName != nil ? bodyName : @"HiraMinPro-W3") size:cell] retain];
    if (font == nil) {
        font = [[NSFont systemFontOfSize:cell] retain];
    }
    [headingFont release];
    headingFont = [[NSFont fontWithName:@"HiraKakuProN-W6" size:cell] retain];
    if (headingFont == nil) {
        headingFont = [[NSFont fontWithName:@"HiraKakuPro-W6" size:cell] retain];
    }
    if (headingFont == nil) {
        headingFont = [font retain];
    }

    NSSize size = [self bounds].size;
    columns = MAX(1, (int)floorf((size.width - AW_V_MARGIN_X * 2) / pitch));
    rows = MAX(5, (int)floorf((size.height - AW_V_MARGIN_TOP - AW_V_MARGIN_BOTTOM) / cell) - 1);   // 1 字分はぶら下げ用

    [cells setLength:0];
    [pageStarts setLength:0];
    [rubies removeAllObjects];
    cellCount = 0;
    pageCount = 0;
    [self newPage];

    // 行の頭に来てはいけない字（前の行の下にぶら下げる）と、行の終わりに来てはいけない字
    AWVCharSet hanging = AWVMakeCharSet(AWStr("、。，．」』）〕］｝〉》】"));
    AWVCharSet opening = AWVMakeCharSet(AWStr("「『（〔［｛〈《【"));
    // 90 度回す字、右上に寄せる字、少し右上に寄せる小さい字
    AWVCharSet rotate = AWVMakeCharSet(AWStr("ー－―‐～〜…‥（）〔〕［］｛｝〈〉《》「」『』【】＝→←"));
    AWVCharSet punct = AWVMakeCharSet(AWStr("、。，．"));
    AWVCharSet small = AWVMakeCharSet(AWStr("ぁぃぅぇぉっゃゅょゎァィゥェォッャュョヮヵヶ"));

    unsigned int length = [text length];
    unsigned int lineStart = 0, lineEnd = 0, contentsEnd = 0;
    int col = 0;
    BOOL anything = NO;
    while (lineEnd < length) {
        [text getLineStart:&lineStart end:&lineEnd contentsEnd:&contentsEnd forRange:NSMakeRange(lineEnd, 0)];
        unsigned int titleStart = 0;
        int level = [AWOutlineParser headingLevelInString:text lineStart:lineStart
                                              contentsEnd:contentsEnd titleStart:&titleStart];
        NSString *line;
        unsigned int source;
        int indent = 0;
        BOOL isHeading = (level > 0);
        if (isHeading) {
            line = [text substringWithRange:NSMakeRange(titleStart, contentsEnd - titleStart)];
            source = titleStart;
            indent = AW_V_HEAD_INDENT + (level - 1);
            // 大見出し（章）の前で改ページ（ページの頭なら要らない）
            if (level == 1 && anything && col > 0) {
                col = 0;
                [self newPage];
            }
        } else {
            line = [text substringWithRange:NSMakeRange(lineStart, contentsEnd - lineStart)];
            source = lineStart;
            if (!anything && [line length] == 0) {
                continue;   // 先頭の空行は出さない
            }
        }
        anything = YES;

        // ルビの書き方を取り除いて親文字だけをつなげ、ルビの場所を覚えておく。半角の英数字は全角にする
        NSArray *segments = [AWDocxExporter segmentsForLine:line ruby:YES fullWidth:YES];
        NSMutableString *joined = [NSMutableString string];
        NSMutableArray *rubyRanges = [NSMutableArray array];
        unsigned int s;
        for (s = 0; s < [segments count]; s++) {
            NSDictionary *segment = [segments objectAtIndex:s];
            NSString *segmentText = [segment objectForKey:AW_RUBY_TEXT];
            NSString *rubyText = [segment objectForKey:AW_RUBY_RUBY];
            if (rubyText != nil) {
                [rubyRanges addObject:[NSArray arrayWithObjects:
                                          [NSNumber numberWithUnsignedInt:[joined length]],
                                          [NSNumber numberWithUnsignedInt:[joined length] + [segmentText length]],
                                          rubyText, nil]];
            }
            [joined appendString:segmentText];
        }
        unsigned int lineLength = [line length];
        unsigned int nextRuby = 0;
        unsigned int rubyFirstCell = 0;

        // 1 字ずつ置く
        unsigned int n = [joined length];
        unsigned int i = 0;
        int row = indent;
        while (i < n) {
            if (nextRuby < [rubyRanges count]
                && [[[rubyRanges objectAtIndex:nextRuby] objectAtIndex:0] unsignedIntValue] == i) {
                rubyFirstCell = cellCount;
            }
            unichar c = [joined characterAtIndex:i];
            unsigned char len = 1;
            if (c >= 0xD800 && c <= 0xDBFF && i + 1 < n) {
                len = 2;
            }
            if (row >= rows) {
                if (len == 1 && AWVCharIn(c, &hanging) && row == rows) {
                    // ぶら下げ：前の行のいちばん下に置く
                } else {
                    row = 0;
                    col++;
                }
            } else if (row == rows - 1 && len == 1 && AWVCharIn(c, &opening)) {
                row = 0;   // 行の終わりに始めのかっこは置かず、次の行へ
                col++;
            }
            if (col >= columns) {
                col = 0;
                [self newPage];
            }
            AWVerticalCell item;
            item.chars[0] = c;
            item.chars[1] = (len == 2) ? [joined characterAtIndex:i + 1] : 0;
            item.length = len;
            item.col = (unsigned short)col;
            item.row = (unsigned short)row;
            item.flags = isHeading ? AWVHeading : 0;
            // ルビの書き方を取り除いた分だけずれるが、ページを探すには十分
            item.source = source + MIN(i, (lineLength > 0) ? lineLength - 1 : 0);
            if (len == 1) {
                if (AWVCharIn(c, &rotate)) {
                    item.flags |= AWVRotate;
                } else if (AWVCharIn(c, &punct)) {
                    item.flags |= AWVPunct;
                } else if (AWVCharIn(c, &small)) {
                    item.flags |= AWVSmall;
                }
            }
            [cells appendBytes:&item length:sizeof(item)];
            cellCount++;
            row++;
            i += len;
            if (nextRuby < [rubyRanges count]) {
                NSArray *range = [rubyRanges objectAtIndex:nextRuby];
                if ([[range objectAtIndex:1] unsignedIntValue] == i) {
                    [rubies addObject:[NSArray arrayWithObjects:
                                          [NSNumber numberWithUnsignedInt:rubyFirstCell],
                                          [NSNumber numberWithUnsignedInt:cellCount - rubyFirstCell],
                                          [range objectAtIndex:2], nil]];
                    nextRuby++;
                }
            }
        }
        // 次の段落（空の行も）は次の行から
        col++;
        if (col >= columns) {
            col = 0;
            [self newPage];
        }
    }
    // 最後のページが空なら数えない
    if (pageCount > 1 && [self startOfPage:pageCount - 1] == cellCount) {
        [pageStarts setLength:(pageCount - 1) * sizeof(unsigned int)];
        pageCount--;
    }
}

#pragma mark 描く

// 右から col 行目の、行の真ん中の x
- (float)columnCenter:(int)col
{
    float width = columns * pitch;
    float right = floorf(([self bounds].size.width + width) / 2.0f);
    return right - pitch * (col + 0.5f);
}

- (float)gridTop
{
    return AW_V_MARGIN_TOP;
}

- (void)drawRect:(NSRect)rect
{
    if ([AWDocument isNightPaper]) {
        // 夜の色では、字が太って見えないように「なめらか表示」だけやめる（本文欄の AWTextView と同じ）
        CGContextRef context = (CGContextRef)[[NSGraphicsContext currentContext] graphicsPort];
        CGContextSaveGState(context);
        CGContextSetShouldSmoothFonts(context, false);
        [self drawPageInRect:rect];
        CGContextRestoreGState(context);
    } else {
        [self drawPageInRect:rect];
    }
}

// 左右の端に、めくれることを知らせる薄い三角を描く（左＝次のページ、右＝前のページ）
- (void)drawTurnMarksWithColor:(NSColor *)color
{
    NSRect bounds = [self bounds];
    float midY = floorf((AW_V_MARGIN_TOP + bounds.size.height - AW_V_MARGIN_BOTTOM) / 2.0f);
    float h = 7.0f, w = 7.0f;
    [color set];
    if (currentPage + 1 < pageCount) {
        float x = 13.0f;   // 左向きの三角
        NSBezierPath *path = [NSBezierPath bezierPath];
        [path moveToPoint:NSMakePoint(x, midY)];
        [path lineToPoint:NSMakePoint(x + w, midY - h)];
        [path lineToPoint:NSMakePoint(x + w, midY + h)];
        [path closePath];
        [path fill];
    }
    if (currentPage > 0) {
        float x = bounds.size.width - 13.0f;   // 右向きの三角
        NSBezierPath *path = [NSBezierPath bezierPath];
        [path moveToPoint:NSMakePoint(x, midY)];
        [path lineToPoint:NSMakePoint(x - w, midY - h)];
        [path lineToPoint:NSMakePoint(x - w, midY + h)];
        [path closePath];
        [path fill];
    }
}

- (void)drawPageInRect:(NSRect)rect
{
    [self layoutIfNeeded];
    NSColor *paper = [AWDocument paperColor];
    NSColor *ink = [AWDocument textColor];
    [paper set];
    NSRectFill(rect);
    if (cellCount == 0 || font == nil) {
        return;
    }
    if (currentPage >= pageCount) {
        currentPage = pageCount - 1;
    }
    NSRect bounds = [self bounds];
    float top = [self gridTop];
    int col, row;
    const AWVerticalCell *list0 = (const AWVerticalCell *)[cells bytes];

    // ページ番号（下の真ん中に小さく）
    NSDictionary *numberAttrs = [NSDictionary dictionaryWithObjectsAndKeys:
                                    [NSFont systemFontOfSize:10.0f], NSFontAttributeName,
                                    [[paper colorUsingColorSpaceName:NSCalibratedRGBColorSpace]
                                        blendedColorWithFraction:0.5 ofColor:ink], NSForegroundColorAttributeName, nil];
    // 番号は、下の欄と同じ数え方（delegate が教えてくれれば）にそろえる
    NSString *number = nil;
    if ([delegate respondsToSelector:@selector(verticalView:pageLabelForLocation:)]) {
        unsigned int index = MIN([self startOfPage:currentPage], cellCount - 1);
        number = [delegate verticalView:self pageLabelForLocation:list0[index].source];
    }
    if (number == nil) {
        number = [NSString stringWithFormat:@"%u / %u", currentPage + 1, pageCount];
    }
    NSSize numberSize = [number sizeWithAttributes:numberAttrs];
    [number drawAtPoint:NSMakePoint(floorf((bounds.size.width - numberSize.width) / 2.0f),
                                    bounds.size.height - AW_V_MARGIN_BOTTOM / 2.0f - numberSize.height / 2.0f)
         withAttributes:numberAttrs];
    [self drawTurnMarksWithColor:[[paper colorUsingColorSpaceName:NSCalibratedRGBColorSpace]
                                     blendedColorWithFraction:0.22 ofColor:ink]];

    unsigned int start = [self startOfPage:currentPage];
    unsigned int end = [self startOfPage:currentPage + 1];
    const AWVerticalCell *list = (const AWVerticalCell *)[cells bytes];
    NSDictionary *bodyAttrs = [NSDictionary dictionaryWithObjectsAndKeys:
                                  font, NSFontAttributeName, ink, NSForegroundColorAttributeName, nil];
    NSDictionary *headAttrs = [NSDictionary dictionaryWithObjectsAndKeys:
                                  headingFont, NSFontAttributeName, ink, NSForegroundColorAttributeName, nil];
    NSSize wide = [AWStr("永") sizeWithAttributes:bodyAttrs];
    NSSize wideHead = [AWStr("永") sizeWithAttributes:headAttrs];

    // ふつうの字は、行ごとに「1 字 1 行」の文字列にまとめて 1 回で描く（速さのため。原稿用紙と同じやり方）。
    // 回す字・右上に寄せる字・ぶら下げ・2 つで 1 字の字だけは、1 字ずつ描く
    unsigned int slotCount = (unsigned int)(columns * rows);
    unichar *slots = (unichar *)malloc(sizeof(unichar) * slotCount);
    BOOL *used = (BOOL *)calloc(columns, sizeof(BOOL));
    BOOL *headingColumn = (BOOL *)calloc(columns, sizeof(BOOL));
    if (slots == NULL || used == NULL || headingColumn == NULL) {
        free(slots);
        free(used);
        free(headingColumn);
        return;
    }
    unsigned int k;
    for (k = 0; k < slotCount; k++) {
        slots[k] = 0x3000;   // 全角の空白
    }
    unsigned int i;
    for (i = start; i < end && i < cellCount; i++) {
        AWVerticalCell item = list[i];
        if (item.col >= columns) {
            continue;
        }
        BOOL special = (item.flags & (AWVRotate | AWVPunct | AWVSmall)) || item.length != 1 || item.row >= rows;
        if (!special) {
            slots[item.col * rows + item.row] = item.chars[0];
            used[item.col] = YES;
            if (item.flags & AWVHeading) {
                headingColumn[item.col] = YES;
            }
            continue;
        }
        NSString *ch = [NSString stringWithCharacters:item.chars length:item.length];
        NSDictionary *attrs = (item.flags & AWVHeading) ? headAttrs : bodyAttrs;
        NSSize size = (item.length == 1 && item.chars[0] >= 0x2E80) ? ((item.flags & AWVHeading) ? wideHead : wide)
                                                                     : [ch sizeWithAttributes:attrs];
        float cx = [self columnCenter:item.col];
        float cy = top + item.row * cell + cell / 2.0f;
        if (item.flags & AWVRotate) {
            [NSGraphicsContext saveGraphicsState];
            NSAffineTransform *transform = [NSAffineTransform transform];
            [transform translateXBy:cx yBy:cy];
            [transform rotateByDegrees:90.0f];
            [transform concat];
            [ch drawAtPoint:NSMakePoint(-size.width / 2.0f, -size.height / 2.0f) withAttributes:attrs];
            [NSGraphicsContext restoreGraphicsState];
            continue;
        }
        float dx = 0, dy = 0;
        if (item.flags & AWVPunct) {
            dx = cell * 0.55f;    // 「、。」は右上へ
            dy = -cell * 0.55f;
        } else if (item.flags & AWVSmall) {
            dx = cell * 0.10f;
            dy = -cell * 0.08f;
        }
        [ch drawAtPoint:NSMakePoint(cx - size.width / 2.0f + dx, cy - size.height / 2.0f + dy) withAttributes:attrs];
    }

    // 行ごとにまとめて描く。1 行の高さを字の大きさにそろえ、字が真ん中に来るよう少し下げる
    NSMutableParagraphStyle *style = [[[NSMutableParagraphStyle alloc] init] autorelease];
    [style setAlignment:NSCenterTextAlignment];
    [style setMinimumLineHeight:cell];
    [style setMaximumLineHeight:cell];
    [style setLineBreakMode:NSLineBreakByClipping];
    NSMutableDictionary *columnBody = [[bodyAttrs mutableCopy] autorelease];
    [columnBody setObject:style forKey:NSParagraphStyleAttributeName];
    NSMutableDictionary *columnHead = [[headAttrs mutableCopy] autorelease];
    [columnHead setObject:style forKey:NSParagraphStyleAttributeName];
    NSMutableString *column = [NSMutableString stringWithCapacity:rows * 2];
    for (col = 0; col < columns; col++) {
        if (!used[col]) {
            continue;
        }
        [column setString:@""];
        for (row = 0; row < rows; row++) {
            if (row > 0) {
                [column appendString:@"\n"];
            }
            [column appendFormat:@"%C", slots[col * rows + row]];
        }
        NSDictionary *attrs = headingColumn[col] ? columnHead : columnBody;
        NSSize size = headingColumn[col] ? wideHead : wide;
        float shift = (cell - size.height) / 2.0f;
        float cx = [self columnCenter:col];
        [column drawInRect:NSMakeRect(cx - cell * 1.5f, top + shift, cell * 3.0f, rows * cell + cell)
            withAttributes:attrs];
    }
    free(slots);
    free(used);
    free(headingColumn);

    // ルビ：親文字の右の、行と行のすき間に小さく
    unsigned int r;
    float gap = pitch - cell;
    for (r = 0; r < [rubies count]; r++) {
        NSArray *entry = [rubies objectAtIndex:r];
        unsigned int first = [[entry objectAtIndex:0] unsignedIntValue];
        unsigned int count = [[entry objectAtIndex:1] unsignedIntValue];
        if (first + count <= start || first >= end || count == 0) {
            continue;   // このページのルビではない
        }
        NSString *ruby = [entry objectAtIndex:2];
        unsigned int m = [ruby length];
        float rubyPitch = cell * count / m;
        NSFont *rubyFont = [NSFont fontWithName:[font fontName] size:MIN(cell * 0.5f, MIN(rubyPitch * 0.95f, gap * 0.9f))];
        NSDictionary *rubyAttrs = [NSDictionary dictionaryWithObjectsAndKeys:
                                      rubyFont, NSFontAttributeName, ink, NSForegroundColorAttributeName, nil];
        unsigned int q;
        for (q = 0; q < m; q++) {
            float t = (q + 0.5f) * count / m;
            unsigned int index = first + MIN((unsigned int)t, count - 1);
            if (index < start || index >= end) {
                continue;   // 親文字が前後のページにまたがった分は描かない
            }
            AWVerticalCell item = list[index];
            float frac = t - (unsigned int)t;
            if ((unsigned int)t >= count) {
                frac = 0.999f;
            }
            NSString *ch = [ruby substringWithRange:NSMakeRange(q, 1)];
            NSSize size = [ch sizeWithAttributes:rubyAttrs];
            float cx = [self columnCenter:item.col] + cell / 2.0f + gap * 0.42f;   // 親文字の右のすき間
            float cy = top + item.row * cell + frac * cell;
            [ch drawAtPoint:NSMakePoint(cx - size.width / 2.0f, cy - size.height / 2.0f) withAttributes:rubyAttrs];
        }
    }
}

#pragma mark めくる

- (void)goToPage:(int)page
{
    if (pageCount == 0) {
        return;
    }
    page = MAX(0, MIN(page, (int)pageCount - 1));
    if ((unsigned int)page != currentPage) {
        currentPage = (unsigned int)page;
        [self setNeedsDisplay:YES];
    }
}

- (void)keyDown:(NSEvent *)event
{
    switch ([event keyCode]) {
    case 123:   // ←：次のページ（縦書きは左へ進む）
    case 49:    // スペース
    case 121:   // Page Down
    case 125:   // ↓
        [self goToPage:(int)currentPage + 1];
        break;
    case 124:   // →：前のページ
    case 116:   // Page Up
    case 126:   // ↑
        [self goToPage:(int)currentPage - 1];
        break;
    case 115:   // Home
        [self goToPage:0];
        break;
    case 119:   // End
        [self goToPage:(int)pageCount - 1];
        break;
    case 53:    // Esc：横書きに戻る
        if ([delegate respondsToSelector:@selector(toggleVerticalReading:)]) {
            [delegate toggleVerticalReading:self];
        }
        break;
    default:
        [super keyDown:event];
        break;
    }
}

// 左半分をクリックで次、右半分で前
- (void)mouseDown:(NSEvent *)event
{
    NSPoint point = [self convertPoint:[event locationInWindow] fromView:nil];
    if (point.x < [self bounds].size.width / 2.0f) {
        [self goToPage:(int)currentPage + 1];
    } else {
        [self goToPage:(int)currentPage - 1];
    }
}

// ホイール（トラックパッドの 2 本指）：下へで次、上へで前。めくりすぎないように 0.25 秒あける
- (void)scrollWheel:(NSEvent *)event
{
    float delta = [event deltaY];
    NSTimeInterval now = AWNow();
    if (fabsf(delta) < 0.5f || now - lastWheel < 0.25) {
        return;
    }
    lastWheel = now;
    [self goToPage:(int)currentPage + ((delta < 0) ? 1 : -1)];
}

@end
