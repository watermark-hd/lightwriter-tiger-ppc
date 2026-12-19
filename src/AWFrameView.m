// AWFrameView.m

#import "AWFrameView.h"
#import "AWDocument.h"

#define AW_FRAME_MARGIN  8.0f   // 枠の太さ（ポイント）
#define AW_SHEET_WIDTH   3.0f   // 紙 1 枚がのぞく幅
#define AW_SHEET_MAX     5      // 重なって見える紙の最大の枚数

@implementation AWFrameView

+ (BOOL)isSupported
{
    return floor(NSAppKitVersionNumber) >= 1343;   // 1343 が 10.10
}

+ (float)leftMargin
{
    return AW_FRAME_MARGIN;
}

// 枚数が増えても欄の幅が変わらないよう（本文を並べ直さないよう）、最大の枚数の分をいつも空けておく
+ (float)rightMarginWithSheets:(BOOL)flag
{
    return flag ? AW_SHEET_WIDTH * AW_SHEET_MAX + 4.0f : AW_FRAME_MARGIN;
}

- (id)initWithFrame:(NSRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil) {
        sheetCount = 3;
    }
    return self;
}

- (void)setPaperRect:(NSRect)rect showsSheets:(BOOL)flag
{
    paperRect = rect;
    showsSheets = flag;
    [self setNeedsDisplay:YES];
}

- (void)setPageCount:(unsigned int)pages
{
    int count = (pages >= 100) ? 5 : ((pages >= 30) ? 4 : 3);
    if (count != sheetCount) {
        sheetCount = count;
        [self setNeedsDisplay:YES];
    }
}

- (BOOL)isOpaque
{
    return YES;
}

// 枠をつまむとウインドウが動く（メタル調のウインドウと同じ）
- (BOOL)mouseDownCanMoveWindow
{
    return YES;
}

- (void)setFrameSize:(NSSize)size
{
    // ウインドウの大きさが変わったら、欄と同じように内側も伸び縮みさせる
    NSSize old = [self frame].size;
    [super setFrameSize:size];
    paperRect.size.width += size.width - old.width;
    paperRect.size.height += size.height - old.height;
    [self setNeedsDisplay:YES];
}

- (void)drawRect:(NSRect)rect
{
    [[AWDocument frameColor] set];
    NSRectFill(rect);

    // 画面のいちばん細い線（Retina なら 0.5 ポイント）
    float hair = 1.0f;
    if ([[self window] respondsToSelector:@selector(backingScaleFactor)]) {
        hair = 1.0f / MAX(1.0f, [[[self window] valueForKey:@"backingScaleFactor"] floatValue]);
    }

    // 重なった紙：外側の 1 枚ほど少し短く、少し暗く
    if (showsSheets) {
        BOOL night = [AWDocument isNightPaper];
        NSColor *paper = [[AWDocument paperColor] colorUsingColorSpaceName:NSCalibratedRGBColorSpace];
        NSColor *shade = night ? [NSColor whiteColor] : [NSColor blackColor];
        int i;
        for (i = sheetCount - 1; i >= 0; i--) {
            float inset = 3.0f + i * 2.5f;
            NSRect sheet = NSMakeRect(NSMaxX(paperRect) + i * AW_SHEET_WIDTH, NSMinY(paperRect) + inset,
                                      AW_SHEET_WIDTH, NSHeight(paperRect) - inset * 2);
            [[paper blendedColorWithFraction:0.02f + i * 0.02f ofColor:shade] set];
            NSRectFill(sheet);
            [[AWDocument frameLineColor] set];
            NSRectFill(NSMakeRect(NSMaxX(sheet) - hair, NSMinY(sheet), hair, NSHeight(sheet)));
            NSRectFill(NSMakeRect(NSMinX(sheet), NSMinY(sheet), AW_SHEET_WIDTH, hair));
            NSRectFill(NSMakeRect(NSMinX(sheet), NSMaxY(sheet) - hair, AW_SHEET_WIDTH, hair));
        }
    }

    // 3 つの欄のまわりの細い線（欄はこの部品の上に載るので、外側に少しはみ出した分だけが見える）
    [[AWDocument frameLineColor] set];
    NSRectFill(NSInsetRect(paperRect, -hair, -hair));
}

@end
