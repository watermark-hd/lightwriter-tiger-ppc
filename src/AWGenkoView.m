// AWGenkoView.m

#import "AWGenkoView.h"
#import "AWOutlineParser.h"
#import "AWDocxExporter.h"
#import "AWCommon.h"
#import "AWRuby.h"

// 原稿用紙の形
#define AW_COLS        20      // 1 枚の行数（右から左へ）
#define AW_ROWS        20      // 1 行のマス数（上から下へ）
#define AW_MM          2.8346f // 1 mm（ポイント）
#define AW_PAGE_W      841.89f // A4 横置き
#define AW_PAGE_H      595.28f
#define AW_CELL        (9.0f * AW_MM)   // マスの大きさ
#define AW_GAP         (2.5f * AW_MM)   // 行と行のすき間
#define AW_CENTER      (12.0f * AW_MM)  // 真ん中の欄（版心）の幅
#define AW_GENKO_LINE_SHIFT 0.0f
#define AW_FONT_RATIO  0.70f            // 字の大きさ（マスに対する割合）        // 行ごとにまとめて描くときの上下の微調整（見比べて決める）

// 1 文字分の置き場所
enum {
    AWCellRotate   = 1,   // 90 度回す（ー・かっこ・……など）
    AWCellPunct    = 2,   // 右上に寄せる（、。）
    AWCellSmall    = 4,   // 少し右上に寄せる（小さい ゃ っ など）
    AWCellHeading  = 8    // 見出しの字
};
typedef struct {
    unichar chars[2];     // 文字（絵文字などは 2 つで 1 文字）
    unsigned char length;
    unsigned char col;    // 右から何行目か（0〜19）
    unsigned char row;    // 上から何マス目か（0〜19。20 はぶら下げ）
    unsigned char flags;
} AWGenkoCell;

// 文字の一覧（調べるたびに文字列を作らないよう、unichar の配列で持つ）
typedef struct {
    unichar chars[64];
    unsigned int count;
} AWCharSet;

static AWCharSet AWMakeCharSet(NSString *list)
{
    AWCharSet set;
    set.count = MIN([list length], (unsigned int)64);
    [list getCharacters:set.chars range:NSMakeRange(0, set.count)];
    return set;
}

// ch が set の中にあれば YES
static BOOL AWCharIn(unichar ch, const AWCharSet *set)
{
    unsigned int i;
    for (i = 0; i < set->count; i++) {
        if (set->chars[i] == ch) {
            return YES;
        }
    }
    return NO;
}

@interface AWGenkoView (Private)
- (void)layoutText:(NSString *)text includeHeadings:(BOOL)includeHeadings keepHeadings:(NSIndexSet *)keepHeadings chapterBreak:(BOOL)chapterBreak ruby:(BOOL)ruby;
- (void)drawPage:(unsigned int)page atY:(float)top;
@end

@implementation AWGenkoView

- (id)initWithText:(NSString *)text
             title:(NSString *)aTitle
   includeHeadings:(BOOL)includeHeadings
      keepHeadings:(NSIndexSet *)keepHeadings
      chapterBreak:(BOOL)chapterBreak
              ruby:(BOOL)ruby
{
    self = [super initWithFrame:NSMakeRect(0, 0, AW_PAGE_W, AW_PAGE_H)];
    if (self == nil) {
        return nil;
    }
    title = [aTitle copy];
    font = [[NSFont fontWithName:@"HiraMinProN-W3" size:AW_CELL * AW_FONT_RATIO] retain];
    if (font == nil) {
        font = [[NSFont fontWithName:@"HiraMinPro-W3" size:AW_CELL * AW_FONT_RATIO] retain];
    }
    if (font == nil) {
        font = [[NSFont systemFontOfSize:AW_CELL * AW_FONT_RATIO] retain];
    }
    headingFont = [[NSFont fontWithName:@"HiraKakuProN-W6" size:AW_CELL * AW_FONT_RATIO] retain];
    if (headingFont == nil) {
        headingFont = [[NSFont fontWithName:@"HiraKakuPro-W6" size:AW_CELL * AW_FONT_RATIO] retain];
    }
    if (headingFont == nil) {
        headingFont = [font retain];
    }
    cells = [[NSMutableData alloc] init];
    pageStarts = [[NSMutableArray alloc] init];
    rubies = [[NSMutableArray alloc] init];
    [self layoutText:text includeHeadings:includeHeadings keepHeadings:keepHeadings chapterBreak:chapterBreak ruby:ruby];
    [self setFrameSize:NSMakeSize(AW_PAGE_W, AW_PAGE_H * MAX(1, pageCount))];
    return self;
}

- (void)dealloc
{
    [cells release];
    [pageStarts release];
    [rubies release];
    [title release];
    [font release];
    [headingFont release];
    [super dealloc];
}

- (BOOL)isFlipped
{
    return YES;   // 上から下へ並べるので、y=0 を上にする
}

- (unsigned int)pageCount
{
    return pageCount;
}

#pragma mark 文字をマスに並べる

- (void)layoutText:(NSString *)text includeHeadings:(BOOL)includeHeadings keepHeadings:(NSIndexSet *)keepHeadings chapterBreak:(BOOL)chapterBreak ruby:(BOOL)ruby
{
    // 行の頭に来てはいけない字（前の行の下にぶら下げる）と、行の終わりに来てはいけない字
    AWCharSet hanging = AWMakeCharSet(AWStr("、。，．」』）〕］｝〉》】"));
    AWCharSet opening = AWMakeCharSet(AWStr("「『（〔［｛〈《【"));
    // 90 度回す字、右上に寄せる字、少し右上に寄せる小さい字
    AWCharSet rotate = AWMakeCharSet(AWStr("ー－―‐～〜…‥（）〔〕［］｛｝〈〉《》「」『』【】＝→←"));
    AWCharSet punct = AWMakeCharSet(AWStr("、。，．"));
    AWCharSet small = AWMakeCharSet(AWStr("ぁぃぅぇぉっゃゅょゎァィゥェォッャュョヮヵヶ"));

    unsigned int length = [text length];
    NSUInteger lineStart = 0, lineEnd = 0, contentsEnd = 0;
    int page = 0, col = 0;
    BOOL anything = NO;
    BOOL breakPending = NO;
    [pageStarts addObject:[NSNumber numberWithUnsignedInt:0]];

    while (lineEnd < length) {
        [text getLineStart:&lineStart end:&lineEnd contentsEnd:&contentsEnd forRange:NSMakeRange(lineEnd, 0)];
        unsigned int titleStart = 0;
        int level = [AWOutlineParser headingLevelInString:text lineStart:lineStart
                                              contentsEnd:contentsEnd titleStart:&titleStart];
        NSString *line;
        int indent = 0;
        BOOL isHeading = NO;
        if (level > 0) {
            BOOL pageBreak = chapterBreak && level == 1 && anything;
            if (!includeHeadings) {
                breakPending = breakPending || pageBreak;
                if (![keepHeadings containsIndex:lineStart]) {
                    continue;
                }
            }
            line = [text substringWithRange:NSMakeRange(titleStart, contentsEnd - titleStart)];
            if (includeHeadings) {   // 短い名前を付けて残した行は、本文と同じに書く
                indent = 2 + level;   // 見出しは 3〜5 マス下げる
                isHeading = YES;
            }
            breakPending = breakPending || pageBreak;
        } else {
            line = [text substringWithRange:NSMakeRange(lineStart, contentsEnd - lineStart)];
            if (!anything && [line length] == 0) {
                continue;   // 先頭の空行は書かない
            }
        }
        // 章の前の改ページ（ページの頭なら要らない）
        if (breakPending) {
            if (col > 0) {
                page++;
                col = 0;
                [pageStarts addObject:[NSNumber numberWithUnsignedInt:cellCount]];
            }
            breakPending = NO;
        }
        anything = YES;
        // ルビの書き方を取り除いて親文字だけをつなげ、ルビの場所（何文字目から何文字か）を覚えておく
        NSArray *segments = [AWDocxExporter segmentsForLine:line ruby:ruby fullWidth:YES];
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
        line = joined;
        unsigned int nextRuby = 0;          // 次に来るルビ（rubyRanges の何番目か）
        unsigned int rubyFirstCell = 0;     // 今のルビの親文字の最初のマス

        // 1 文字ずつマスに置く
        unsigned int n = [line length];
        unsigned int i = 0;
        int row = indent;
        while (i < n) {
            if (nextRuby < [rubyRanges count]
                && [[[rubyRanges objectAtIndex:nextRuby] objectAtIndex:0] unsignedIntValue] == i) {
                rubyFirstCell = cellCount;   // ルビの親文字が始まる
            }
            unichar c = [line characterAtIndex:i];
            unsigned char len = 1;
            if (c >= 0xD800 && c <= 0xDBFF && i + 1 < n) {
                len = 2;   // 2 つで 1 文字（絵文字など）
            }
            if (row >= AW_ROWS) {
                if (len == 1 && AWCharIn(c, &hanging) && row == AW_ROWS) {
                    // ぶら下げ：前の行のいちばん下に置く（row 20）
                } else {
                    row = 0;
                    col++;
                }
            } else if (row == AW_ROWS - 1 && len == 1 && AWCharIn(c, &opening)) {
                row = 0;   // 行の終わりに始めのかっこは置かず、次の行へ
                col++;
            }
            if (col >= AW_COLS) {
                page++;
                col = 0;
                [pageStarts addObject:[NSNumber numberWithUnsignedInt:cellCount]];
            }

            AWGenkoCell cell;
            cell.chars[0] = c;
            cell.chars[1] = (len == 2) ? [line characterAtIndex:i + 1] : 0;
            cell.length = len;
            cell.col = (unsigned char)col;
            cell.row = (unsigned char)row;
            cell.flags = 0;
            if (len == 1) {
                if (AWCharIn(c, &rotate)) {
                    cell.flags |= AWCellRotate;
                } else if (AWCharIn(c, &punct)) {
                    cell.flags |= AWCellPunct;
                } else if (AWCharIn(c, &small)) {
                    cell.flags |= AWCellSmall;
                }
            }
            if (isHeading) {
                cell.flags |= AWCellHeading;
            }
            [cells appendBytes:&cell length:sizeof(cell)];
            cellCount++;
            row++;
            i += len;
            if (nextRuby < [rubyRanges count]) {
                NSArray *range = [rubyRanges objectAtIndex:nextRuby];
                if ([[range objectAtIndex:1] unsignedIntValue] == i) {
                    // ルビの親文字が終わった：何マス目から何マスに、どんなルビか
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
        if (col >= AW_COLS) {
            page++;
            col = 0;
            [pageStarts addObject:[NSNumber numberWithUnsignedInt:cellCount]];
        }
    }
    // 最後のページが空なら数えない
    pageCount = [pageStarts count];
    if (pageCount > 1 && [[pageStarts lastObject] unsignedIntValue] == cellCount && col == 0) {
        [pageStarts removeLastObject];
        pageCount--;
    }
}

#pragma mark 描く

// 右から col 行目のマスの左端（ページの中の x）
static float AWColumnX(int col)
{
    float gridWidth = AW_COLS * AW_CELL + (AW_COLS - 2) * AW_GAP + AW_CENTER;
    float left = (AW_PAGE_W - gridWidth) / 2.0f;
    float right = left + gridWidth;
    float x = right - (col + 1) * AW_CELL - col * AW_GAP;
    if (col >= AW_COLS / 2) {
        x -= (AW_CENTER - AW_GAP);   // 真ん中の欄の分、左へ
    }
    return x;
}

static float AWGridTop(void)
{
    return (AW_PAGE_H - AW_ROWS * AW_CELL) / 2.0f;
}

- (void)drawRect:(NSRect)rect
{
    [[NSColor whiteColor] set];
    NSRectFill(rect);
    unsigned int first = (unsigned int)MAX(0.0f, floorf(NSMinY(rect) / AW_PAGE_H));
    unsigned int last = (unsigned int)floorf((NSMaxY(rect) - 0.01f) / AW_PAGE_H);
    unsigned int page;
    for (page = first; page <= last && page < pageCount; page++) {
        [self drawPage:page atY:page * AW_PAGE_H];
    }
}

- (void)drawPage:(unsigned int)page atY:(float)top
{
    float gridTop = top + AWGridTop();
    int col, row;

    // 紙は生成り（原稿用紙らしい、少し黄みのある白）
    [[NSColor colorWithCalibratedRed:0.990 green:0.975 blue:0.930 alpha:1.0] set];
    NSRectFill(NSMakeRect(0, top, AW_PAGE_W, AW_PAGE_H));

    // マス目（朱色）
    NSColor *red = [NSColor colorWithCalibratedRed:0.82f green:0.32f blue:0.22f alpha:1.0f];
    [red set];
    for (col = 0; col < AW_COLS; col++) {
        float x = AWColumnX(col);
        NSBezierPath *frame = [NSBezierPath bezierPathWithRect:NSMakeRect(x, gridTop, AW_CELL, AW_ROWS * AW_CELL)];
        [frame setLineWidth:0.8f];
        [frame stroke];
        NSBezierPath *lines = [NSBezierPath bezierPath];
        for (row = 1; row < AW_ROWS; row++) {
            [lines moveToPoint:NSMakePoint(x, gridTop + row * AW_CELL)];
            [lines lineToPoint:NSMakePoint(x + AW_CELL, gridTop + row * AW_CELL)];
        }
        [lines setLineWidth:0.4f];
        [lines stroke];
    }
    // 外枠
    float leftX = AWColumnX(AW_COLS - 1) - 3.0f;
    float rightX = AWColumnX(0) + AW_CELL + 3.0f;
    NSBezierPath *outer = [NSBezierPath bezierPathWithRect:NSMakeRect(leftX, gridTop - 3.0f,
                                                                      rightX - leftX, AW_ROWS * AW_CELL + 6.0f)];
    [outer setLineWidth:1.4f];
    [outer stroke];
    // 版心（真ん中の欄）の線
    float centerRight = AWColumnX(AW_COLS / 2 - 1);
    float centerLeft = AWColumnX(AW_COLS / 2) + AW_CELL;
    NSBezierPath *center = [NSBezierPath bezierPath];
    [center moveToPoint:NSMakePoint(centerLeft, gridTop - 3.0f)];
    [center lineToPoint:NSMakePoint(centerLeft, gridTop + AW_ROWS * AW_CELL + 3.0f)];
    [center moveToPoint:NSMakePoint(centerRight, gridTop - 3.0f)];
    [center lineToPoint:NSMakePoint(centerRight, gridTop + AW_ROWS * AW_CELL + 3.0f)];
    [center setLineWidth:0.8f];
    [center stroke];

    // 版心の下にページ番号、下の余白の左に「20×20」
    NSDictionary *smallAttrs = [NSDictionary dictionaryWithObjectsAndKeys:
                                   [NSFont systemFontOfSize:8.0f], NSFontAttributeName,
                                   red, NSForegroundColorAttributeName, nil];
    NSString *number = [NSString stringWithFormat:@"%u", page + 1];
    NSSize numberSize = [number sizeWithAttributes:smallAttrs];
    [number drawAtPoint:NSMakePoint((centerLeft + centerRight - numberSize.width) / 2.0f,
                                    gridTop + AW_ROWS * AW_CELL - numberSize.height - 4.0f)
         withAttributes:smallAttrs];
    [@"20 x 20" drawAtPoint:NSMakePoint(leftX, gridTop + AW_ROWS * AW_CELL + 8.0f) withAttributes:smallAttrs];
    if ([title length] > 0) {
        // 題名は版心の上に、1 文字ずつ縦に
        unsigned int i;
        float y = gridTop + 8.0f;
        for (i = 0; i < [title length] && i < 20; i++) {
            NSString *ch = [title substringWithRange:NSMakeRange(i, 1)];
            NSSize size = [ch sizeWithAttributes:smallAttrs];
            [ch drawAtPoint:NSMakePoint((centerLeft + centerRight - size.width) / 2.0f, y) withAttributes:smallAttrs];
            y += size.height;
        }
    }

    // 文字
    unsigned int start = [[pageStarts objectAtIndex:page] unsignedIntValue];
    unsigned int end = (page + 1 < pageCount) ? [[pageStarts objectAtIndex:page + 1] unsignedIntValue] : cellCount;
    const AWGenkoCell *list = (const AWGenkoCell *)[cells bytes];
    NSDictionary *bodyAttrs = [NSDictionary dictionaryWithObjectsAndKeys:
                                  font, NSFontAttributeName, [NSColor blackColor], NSForegroundColorAttributeName, nil];
    NSDictionary *headAttrs = [NSDictionary dictionaryWithObjectsAndKeys:
                                  headingFont, NSFontAttributeName, [NSColor blackColor], NSForegroundColorAttributeName, nil];
    // ふつうの字は、行（20 マス）ごとに「1 マス 1 行」の文字列にまとめて、1 回で描く（速さのため）。
    // 回す字・右上に寄せる字・ぶら下げ・2 つで 1 文字の字だけは、1 文字ずつ描く
    // 3 種類の「行の文字列」：0 ふつう、1 右上に寄せる「、。」、2 少し右上に寄せる小さい字
    unichar slots[3][AW_COLS][AW_ROWS];
    BOOL used[3][AW_COLS];
    int kind;
    BOOL headingColumn[AW_COLS];
    for (kind = 0; kind < 3; kind++) {
        for (col = 0; col < AW_COLS; col++) {
            for (row = 0; row < AW_ROWS; row++) {
                slots[kind][col][row] = 0x3000;   // 全角の空白
            }
            used[kind][col] = NO;
        }
    }
    for (col = 0; col < AW_COLS; col++) {
        headingColumn[col] = NO;
    }
    NSSize wide = [AWStr("永") sizeWithAttributes:bodyAttrs];
    NSSize wideHead = [AWStr("永") sizeWithAttributes:headAttrs];
    unsigned int i;
    for (i = start; i < end; i++) {
        AWGenkoCell cell = list[i];
        // 回す字・寄せる字・ぶら下げ・2 つで 1 文字の字は 1 文字ずつ描く
        // （「、。」も行ごとにまとめてみたが、まとめて描く回数が増えてかえって遅くなった）
        BOOL special = (cell.flags & (AWCellRotate | AWCellPunct | AWCellSmall)) || cell.length != 1 || cell.row >= AW_ROWS;
        if (!special) {
            kind = (cell.flags & AWCellPunct) ? 1 : (cell.flags & AWCellSmall) ? 2 : 0;
            slots[kind][cell.col][cell.row] = cell.chars[0];
            used[kind][cell.col] = YES;
            if (cell.flags & AWCellHeading) {
                headingColumn[cell.col] = YES;
            }
            continue;
        }
        NSString *ch = [NSString stringWithCharacters:cell.chars length:cell.length];
        NSDictionary *attrs = (cell.flags & AWCellHeading) ? headAttrs : bodyAttrs;
        NSSize size;
        if (cell.length == 1 && cell.chars[0] >= 0x2E80) {
            size = (cell.flags & AWCellHeading) ? wideHead : wide;   // 全角の字は測らない
        } else {
            size = [ch sizeWithAttributes:attrs];
        }
        float cx = AWColumnX(cell.col) + AW_CELL / 2.0f;    // マスの真ん中
        float cy = gridTop + cell.row * AW_CELL + AW_CELL / 2.0f;
        if (cell.flags & AWCellRotate) {
            // マスの真ん中を軸に 90 度回して描く（縦書きの形になる）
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
        if (cell.flags & AWCellPunct) {
            dx = AW_CELL * 0.55f;    // 「、。」は右上へ
            dy = -AW_CELL * 0.55f;
        } else if (cell.flags & AWCellSmall) {
            dx = AW_CELL * 0.10f;
            dy = -AW_CELL * 0.08f;
        }
        [ch drawAtPoint:NSMakePoint(cx - size.width / 2.0f + dx, cy - size.height / 2.0f + dy) withAttributes:attrs];
    }

    // 行ごとにまとめて描く。1 行の高さをマスの大きさにそろえ、字はマスの真ん中に来るよう少し下げる
    NSMutableParagraphStyle *style = [[[NSMutableParagraphStyle alloc] init] autorelease];
    [style setAlignment:NSCenterTextAlignment];
    [style setMinimumLineHeight:AW_CELL];
    [style setMaximumLineHeight:AW_CELL];
    [style setLineBreakMode:NSLineBreakByClipping];
    NSMutableDictionary *columnBody = [[bodyAttrs mutableCopy] autorelease];
    [columnBody setObject:style forKey:NSParagraphStyleAttributeName];
    NSMutableDictionary *columnHead = [[headAttrs mutableCopy] autorelease];
    [columnHead setObject:style forKey:NSParagraphStyleAttributeName];
    for (kind = 0; kind < 3; kind++) {
        // 句読点は右上へ、小さい字は少し右上へずらして描く
        float dx = (kind == 1) ? AW_CELL * 0.55f : (kind == 2) ? AW_CELL * 0.10f : 0.0f;
        float dy = (kind == 1) ? -AW_CELL * 0.55f : (kind == 2) ? -AW_CELL * 0.08f : 0.0f;
        for (col = 0; col < AW_COLS; col++) {
            if (!used[kind][col]) {
                continue;
            }
            NSMutableString *column = [NSMutableString stringWithCapacity:AW_ROWS * 2];
            for (row = 0; row < AW_ROWS; row++) {
                if (row > 0) {
                    [column appendString:@"\n"];
                }
                [column appendFormat:@"%C", slots[kind][col][row]];
            }
            NSDictionary *attrs = headingColumn[col] ? columnHead : columnBody;
            NSSize size = headingColumn[col] ? wideHead : wide;
            float shift = (AW_CELL - size.height) / 2.0f;   // 字の高さとマスの差の半分だけ下げる
            [column drawInRect:NSMakeRect(AWColumnX(col) - AW_CELL + dx, gridTop + shift + dy + AW_GENKO_LINE_SHIFT,
                                          AW_CELL * 3.0f, AW_ROWS * AW_CELL + AW_CELL)
                withAttributes:attrs];
        }
    }

    // ルビ：親文字の右の、行と行のすき間に小さく。ルビが長いときは字を小さくして重ならないようにする
    unsigned int r;
    for (r = 0; r < [rubies count]; r++) {
        NSArray *entry = [rubies objectAtIndex:r];
        unsigned int first = [[entry objectAtIndex:0] unsignedIntValue];
        unsigned int count = [[entry objectAtIndex:1] unsignedIntValue];
        if (first < start || first >= end || count == 0) {
            continue;   // このページのルビではない
        }
        NSString *ruby = [entry objectAtIndex:2];
        unsigned int m = [ruby length];
        float pitch = AW_CELL * count / m;   // ルビ 1 字あたりの長さ
        NSFont *rubyFont = [NSFont fontWithName:[font fontName] size:MIN(AW_CELL * 0.32f, pitch * 0.95f)];
        NSDictionary *rubyAttrs = [NSDictionary dictionaryWithObjectsAndKeys:
                                      rubyFont, NSFontAttributeName, [NSColor blackColor], NSForegroundColorAttributeName, nil];
        unsigned int k;
        for (k = 0; k < m; k++) {
            float t = (k + 0.5f) * count / m;          // 親文字の始まりから、マスいくつ分の位置か
            unsigned int index = first + MIN((unsigned int)t, count - 1);
            if (index >= end) {
                break;   // 親文字が次のページへまたがった分は描かない
            }
            AWGenkoCell cell = list[index];
            float frac = t - (unsigned int)t;
            if ((unsigned int)t >= count) {
                frac = 0.999f;
            }
            NSString *ch = [ruby substringWithRange:NSMakeRange(k, 1)];
            NSSize size = [ch sizeWithAttributes:rubyAttrs];
            float cx = AWColumnX(cell.col) + AW_CELL + AW_GAP * 0.5f;   // マスの右のすき間の真ん中
            float cy = gridTop + cell.row * AW_CELL + frac * AW_CELL;
            [ch drawAtPoint:NSMakePoint(cx - size.width / 2.0f, cy - size.height / 2.0f) withAttributes:rubyAttrs];
        }
    }
}

#pragma mark PDF に書き出す（印刷の仕組みを使う）

// 1 ページ = 1 枚の原稿用紙
- (BOOL)knowsPageRange:(NSRangePointer)range
{
    range->location = 1;
    range->length = MAX(1, pageCount);
    return YES;
}

- (NSRect)rectForPage:(NSInteger)page
{
    return NSMakeRect(0, (page - 1) * AW_PAGE_H, AW_PAGE_W, AW_PAGE_H);
}

+ (BOOL)exportText:(NSString *)text
             title:(NSString *)aTitle
            toPath:(NSString *)path
   includeHeadings:(BOOL)includeHeadings
      keepHeadings:(NSIndexSet *)keepHeadings
      chapterBreak:(BOOL)chapterBreak
              ruby:(BOOL)ruby
             pages:(unsigned int *)pages
             error:(NSString **)message
{
    NSTimeInterval start = AWNow();
    AWGenkoView *view = [[[AWGenkoView alloc] initWithText:text title:aTitle
                                           includeHeadings:includeHeadings
                                              keepHeadings:keepHeadings
                                              chapterBreak:chapterBreak
                                                      ruby:ruby] autorelease];
    NSTimeInterval laidOut = AWNow();

    // 用紙は A4 横置き、余白なし（原稿用紙の余白はこの部品が描く）
    NSPrintInfo *info = [[[NSPrintInfo sharedPrintInfo] copy] autorelease];
    [info setPaperSize:NSMakeSize(AW_PAGE_W, AW_PAGE_H)];
    [info setOrientation:NSLandscapeOrientation];
    [info setTopMargin:0];
    [info setBottomMargin:0];
    [info setLeftMargin:0];
    [info setRightMargin:0];
    [info setHorizontalPagination:NSClipPagination];
    [info setVerticalPagination:NSClipPagination];
    [info setHorizontallyCentered:NO];
    [info setVerticallyCentered:NO];

    // ふつうの「印刷」の仕組みで、プリンタの代わりに PDF ファイルへ保存する。
    // （PDFOperationWithView… は全体を 1 枚の長い PDF にしてしまい、ページに分けてくれないため）
    [info setJobDisposition:NSPrintSaveJob];
    [[info dictionary] setObject:path forKey:NSPrintSavePath];
    NSFileManager *manager = [NSFileManager defaultManager];
    if ([manager fileExistsAtPath:path]) {
        [manager removeFileAtPath:path handler:nil];   // 保存の画面で「置き換える」を選んだもの
    }
    NSPrintOperation *operation = [NSPrintOperation printOperationWithView:view printInfo:info];
    // 印刷の画面は出さず、進み具合の画面（何ページ目か）だけ出す（長い原稿は iBook で 1〜2 分かかるため）。
    // この 2 つは 10.4 からある
    if ([operation respondsToSelector:@selector(setShowsProgressPanel:)] && NSApp != nil && [NSApp isRunning]) {
        [operation setShowsPrintPanel:NO];
        [operation setShowsProgressPanel:YES];
    } else {
        [operation setShowPanels:NO];
    }
    BOOL ok = [operation runOperation] && [manager fileExistsAtPath:path];
    if (pages != NULL) {
        *pages = [view pageCount];
    }
    if (!ok && message != NULL) {
        *message = AWStr("PDF を作れませんでした。");
    }
    NSLog(@"[AW] export genko pdf: layout %.3f / draw %.3f sec (%u pages)",
          laidOut - start, AWNow() - laidOut, [view pageCount]);
    return ok;
}

@end
