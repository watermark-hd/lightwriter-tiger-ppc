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
    return self;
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
    NSButton *button = [[NSButton alloc] initWithFrame:NSMakeRect(0, 0, 30, AW_HEADER_BUTTON_HEIGHT)];
    [button setBezelStyle:NSRoundRectBezelStyle];
    [[button cell] setControlSize:NSSmallControlSize];
    [button setFont:[NSFont systemFontOfSize:10.0]];
    [button setTitle:title];
    [button sizeToFit];
    float width = MAX(24.0, [button frame].size.width + 4.0);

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

// 薄い灰色の帯と、下の境目の線（夜の紙の色では濃い紺）
- (void)drawRect:(NSRect)rect
{
    NSRect bounds = [self bounds];
    NSColor *textColor = [AWDocument headerTextColor];
    if (![[titleField textColor] isEqual:textColor]) {
        [titleField setTextColor:textColor];   // 色が変わったときだけ（描くたびに付け直さない）
    }
    [[AWDocument headerColor] set];
    NSRectFill(bounds);
    [[AWDocument headerLineColor] set];
    NSRectFill(NSMakeRect(0, 0, bounds.size.width, 1.0));   // 下の線（y=0 が下）
}

@end
