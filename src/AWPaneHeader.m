// AWPaneHeader.m

#import "AWPaneHeader.h"
#import "AWDocument.h"

// 題名の文字。夜の紙の色では細く描く
@interface AWThinTextField : NSTextField
@end
@implementation AWThinTextField
- (void)drawRect:(NSRect)rect
{
    BOOL thin = AWBeginThinText();
    [super drawRect:rect];
    AWEndThinText(thin);
}
@end

#define AW_HEADER_BUTTON_HEIGHT 18.0

// 10.10 以降の帯のボタン。10.10 以降の丸いボタンは、マウスを載せるまで枠が描かれず、ただの字に見えた。
// 細い枠と薄い地を自分で描いて、いつでもボタンとわかる形にする（2026-12-18、開発者の希望）。
// 色は帯の字の色（昼は暗い色、夜は明るい色）から作るので、昼も夜も合う。Tiger〜10.9 では使わない（Aqua のボタンのまま）
@interface AWHeaderButton : NSButton
{
    NSColor *tintColor;   // 枠と字の色
}
- (void)setTintColor:(NSColor *)color;
@end

@implementation AWHeaderButton

- (void)dealloc
{
    [tintColor release];
    [super dealloc];
}

- (void)setTintColor:(NSColor *)color
{
    [tintColor release];
    tintColor = [color retain];
    [self setNeedsDisplay:YES];
}

// 角の丸い四角の形（bezierPathWithRoundedRect: は 10.5 からなので、円弧をつないで作る）
static NSBezierPath *AWRoundedRectPath(NSRect r, float radius)
{
    NSBezierPath *path = [NSBezierPath bezierPath];
    [path moveToPoint:NSMakePoint(NSMinX(r) + radius, NSMinY(r))];
    [path appendBezierPathWithArcFromPoint:NSMakePoint(NSMaxX(r), NSMinY(r))
                                   toPoint:NSMakePoint(NSMaxX(r), NSMaxY(r)) radius:radius];
    [path appendBezierPathWithArcFromPoint:NSMakePoint(NSMaxX(r), NSMaxY(r))
                                   toPoint:NSMakePoint(NSMinX(r), NSMaxY(r)) radius:radius];
    [path appendBezierPathWithArcFromPoint:NSMakePoint(NSMinX(r), NSMaxY(r))
                                   toPoint:NSMakePoint(NSMinX(r), NSMinY(r)) radius:radius];
    [path appendBezierPathWithArcFromPoint:NSMakePoint(NSMinX(r), NSMinY(r))
                                   toPoint:NSMakePoint(NSMaxX(r), NSMinY(r)) radius:radius];
    [path closePath];
    return path;
}

// 新しい macOS が部品の描き方を自分で決めて（レイヤーで）描かないように、いつも drawRect: で描かせる
- (BOOL)wantsUpdateLayer
{
    return NO;
}

- (void)drawRect:(NSRect)rect
{
    NSRect frame = [self bounds];
    NSView *view = self;
    NSColor *color = (tintColor != nil) ? tintColor : [NSColor controlTextColor];
    NSRect box = NSInsetRect(frame, 1.5f, 1.5f);
    NSBezierPath *path = AWRoundedRectPath(box, 4.0f);
    // 地（押しているあいだは少し濃く）
    [[color colorWithAlphaComponent:[[self cell] isHighlighted] ? 0.25f : 0.08f] set];
    [path fill];
    // 枠
    [[color colorWithAlphaComponent:0.45f] set];
    [path setLineWidth:1.0f];
    [path stroke];
    // 字（真ん中に置く）
    NSDictionary *attributes = [NSDictionary dictionaryWithObjectsAndKeys:
                                   [self font], NSFontAttributeName,
                                   color, NSForegroundColorAttributeName, nil];
    NSString *title = [self title];
    NSSize size = [title sizeWithAttributes:attributes];
    NSPoint point = NSMakePoint(floor(NSMidX(frame) - size.width / 2), floor(NSMidY(frame) - size.height / 2));
    if (![view isFlipped]) {
        point.y = ceil(NSMidY(frame) - size.height / 2);
    }
    [title drawAtPoint:point withAttributes:attributes];
}

@end


@implementation AWPaneHeader

// メタル調のウインドウでも、ここをつまんだときにウインドウが動かないようにする
- (BOOL)mouseDownCanMoveWindow
{
    return NO;
}

- (id)initWithFrame:(NSRect)frame title:(NSString *)title
{
    self = [super initWithFrame:frame];
    if (self == nil) {
        return nil;
    }
    titleField = [[AWThinTextField alloc] initWithFrame:NSMakeRect(8, 4, frame.size.width - 16, 16)];
    [titleField setEditable:NO];
    [titleField setSelectable:NO];
    [titleField setBordered:NO];
    [titleField setDrawsBackground:NO];
    [titleField setFont:[NSFont boldSystemFontOfSize:11.0]];
    [titleField setTextColor:[AWDocument headerTextColor]];
    [[titleField cell] setLineBreakMode:NSLineBreakByTruncatingTail];
    [titleField setAutoresizingMask:NSViewWidthSizable];
    [titleField setStringValue:title];
    [self addSubview:titleField];
    [titleField release];   // self が持つ

    // 紙の色が変わったら、帯も描き直す。これが無いと、新しい macOS では次に何かを押すまで帯が前の色のままで、
    // 夜用の白い字が明るい帯に埋もれて「見出し｜原稿」が読めなかった（2026-12-19、M2 の Mac で開発者が気づいた）
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];   // 型をはっきり書く
    [center addObserver:self
               selector:@selector(appearanceDidChange:)
                   name:AWAppearanceDidChangeNotification
                 object:nil];
    return self;
}

- (void)appearanceDidChange:(NSNotification *)notification
{
    [self setNeedsDisplay:YES];   // 字とボタンの色も drawRect: の中で付け直される
}

- (void)setTitle:(NSString *)title
{
    [titleField setStringValue:title];
}

- (NSButton *)addButtonWithTitle:(NSString *)title
                          target:(id)target
                          action:(SEL)action
                         toolTip:(NSString *)toolTip
{
    NSRect bounds = [self bounds];

    // Aqua の丸いボタン（カードの「リンク」と同じ形）。幅は文字に合わせる
    BOOL drawsOwnButton = (floor(NSAppKitVersionNumber) >= 1343);   // 1343 が 10.10
    Class buttonClass = drawsOwnButton ? [AWHeaderButton class] : [NSButton class];
    NSButton *button = [[buttonClass alloc] initWithFrame:NSMakeRect(0, 0, 30, AW_HEADER_BUTTON_HEIGHT)];
    if (drawsOwnButton) {
        [(AWHeaderButton *)button setTintColor:[AWDocument headerTextColor]];
    }
    [button setBezelStyle:NSRoundRectBezelStyle];
    [[button cell] setControlSize:NSSmallControlSize];
    [button setFont:[NSFont systemFontOfSize:10.0]];
    [button setTitle:title];
    [button sizeToFit];
    float width = MAX(24.0, [button frame].size.width + 4.0);
    if (drawsOwnButton) {
        // 自分で描くボタンは、字の幅に左右の余白を足した幅にする
        NSDictionary *attributes = [NSDictionary dictionaryWithObject:[button font] forKey:NSFontAttributeName];
        width = MAX(28.0, ceil([title sizeWithAttributes:attributes].width) + 16.0);
    }

    buttonsWidth += width + 4.0;
    float x = bounds.size.width - 4.0 - buttonsWidth;
    [button setFrame:NSMakeRect(x, (bounds.size.height - AW_HEADER_BUTTON_HEIGHT) / 2.0,
                                width, AW_HEADER_BUTTON_HEIGHT)];
    [button setTarget:target];   // nil なら、メニューと同じように入力先から順に探す
    [button setAction:action];
    [button setToolTip:toolTip];
    [button setAutoresizingMask:NSViewMinXMargin];   // 右端についていく
    [self addSubview:button];
    [button release];   // self が持つ

    // 題名がボタンに重ならないように縮める
    NSRect titleFrame = [titleField frame];
    titleFrame.size.width = MAX(10.0, x - titleFrame.origin.x - 2.0);
    [titleField setFrame:titleFrame];
    return button;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [buttonColor release];
    [super dealloc];
}

// 薄い灰色の帯と、下の境目の線（夜の紙の色では濃い紺）
- (void)drawRect:(NSRect)rect
{
    NSRect bounds = [self bounds];
    NSColor *textColor = [AWDocument headerTextColor];
    if (![[titleField textColor] isEqual:textColor]) {
        [titleField setTextColor:textColor];   // 色が変わったときだけ（描くたびに付け直さない）
    }
    if (![buttonColor isEqual:textColor]) {
        [buttonColor release];
        buttonColor = [textColor retain];
        // 10.10 以降のボタンは透けて描かれ、夜は紺の上に暗い字になって見えなかった（2026-12-18、High Sierra）。
        // ボタンの字も題名と同じ色にする。Tiger〜10.9 のボタンは白いので、いつもの黒い字のまま
        if (floor(NSAppKitVersionNumber) >= 1343) {   // 1343 が 10.10
            NSEnumerator *e = [[self subviews] objectEnumerator];
            NSView *view;
            while ((view = [e nextObject]) != nil) {
                if ([view isKindOfClass:[AWHeaderButton class]]) {
                    [(AWHeaderButton *)view setTintColor:textColor];
                } else if ([view isKindOfClass:[NSButton class]]) {
                    NSButton *button = (NSButton *)view;
                    NSMutableParagraphStyle *center = [[[NSMutableParagraphStyle alloc] init] autorelease];
                    [center setAlignment:NSCenterTextAlignment];   // 字の色を付けても、ボタンの真ん中に置く
                    NSDictionary *attributes = [NSDictionary dictionaryWithObjectsAndKeys:
                                                   [button font], NSFontAttributeName,
                                                   textColor, NSForegroundColorAttributeName,
                                                   center, NSParagraphStyleAttributeName, nil];
                    NSAttributedString *title = [[NSAttributedString alloc] initWithString:[button title]
                                                                                attributes:attributes];
                    [button setAttributedTitle:title];
                    [title release];
                }
            }
        }
    }
    [[AWDocument headerColor] set];
    NSRectFill(bounds);
    [[AWDocument headerLineColor] set];
    NSRectFill(NSMakeRect(0, 0, bounds.size.width, 1.0));   // 下の線（y=0 が下）
}

@end
