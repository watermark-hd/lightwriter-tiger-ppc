// AWCardView.m

#import "AWCardView.h"
#import "AWCard.h"
#import "AWCommon.h"
#import "AWDocument.h"
#import "AWTextView.h"

// 結びつき先の表示（枠のないボタン）。夜の紙の色では文字を細く描く
@interface AWThinButton : NSButton
@end
@implementation AWThinButton
- (void)drawRect:(NSRect)rect
{
    BOOL thin = AWBeginThinText();
    [super drawRect:rect];
    AWEndThinText(thin);
}
@end

#define AW_LINK_FONT_SIZE 10.0
#define AW_LINK_ROW_HEIGHT 16.0
#define AW_TOP 13.0   // カードの上の余白（画鋲の分）

// Tiger のスティッキーズの色を、文字が読みやすいように少し淡くしたもの
NSColor *AWCardColor(int index)
{
    switch (index) {
    case 1:  return [NSColor colorWithCalibratedRed:0.80 green:0.90 blue:1.00 alpha:1.0];   // 青
    case 2:  return [NSColor colorWithCalibratedRed:0.84 green:0.97 blue:0.80 alpha:1.0];   // 緑
    case 3:  return [NSColor colorWithCalibratedRed:1.00 green:0.86 blue:0.91 alpha:1.0];   // ピンク
    case 4:  return [NSColor colorWithCalibratedRed:0.90 green:0.87 blue:1.00 alpha:1.0];   // 紫
    case 5:  return [NSColor colorWithCalibratedWhite:0.93 alpha:1.0];                       // 灰
    default: return [NSColor colorWithCalibratedRed:1.00 green:0.98 blue:0.78 alpha:1.0];   // 黄
    }
}

NSString *AWCardColorName(int index)
{
    static const char *names[AW_CARD_COLOR_COUNT] = { "黄", "青", "緑", "ピンク", "紫", "灰" };
    if (index < 0 || index >= AW_CARD_COLOR_COUNT) {
        index = 0;
    }
    return AWStr(names[index]);
}

@interface AWCardView (Private)
- (void)updateTextColor;
- (void)toggleDone:(id)sender;
- (void)deleteClicked:(id)sender;
- (void)linkClicked:(id)sender;
- (void)unlinkClicked:(id)sender;
- (void)linkLabelClicked:(id)sender;
- (void)moveUpClicked:(id)sender;
- (void)stepperClicked:(id)sender;
- (void)colorClicked:(id)sender;
- (void)textStorageChanged:(NSNotification *)notification;
- (void)moveDownClicked:(id)sender;
@end

@implementation AWCardView

// メタル調のウインドウでも、ここをつまんだときにウインドウが動かないようにする
- (BOOL)mouseDownCanMoveWindow
{
    return NO;
}

- (id)initWithCard:(AWCard *)aCard delegate:(id)aDelegate
{
    self = [super initWithFrame:NSMakeRect(0, 0, 200, 40)];
    if (self == nil) {
        return nil;
    }
    card = [aCard retain];
    delegate = aDelegate;

    // チェック欄（本文に反映したら印をつける）
    checkbox = [[NSButton alloc] initWithFrame:NSMakeRect(6, AW_TOP - 1, 16, 16)];
    [checkbox setButtonType:NSSwitchButton];
    [[checkbox cell] setControlSize:NSSmallControlSize];
    [checkbox setTitle:@""];
    [checkbox setState:[card isDone] ? NSOnState : NSOffState];
    [checkbox setTarget:self];
    [checkbox setAction:@selector(toggleDone:)];
    [checkbox setToolTip:AWStr("本文に反映したらチェック")];
    [self addSubview:checkbox];
    [checkbox release];

    // 削除ボタン（右上の ×）
    // 小さくて押しにくかったので、字も押せる範囲も大きめにする（2026-12-18、開発者の希望）
    deleteButton = [[NSButton alloc] initWithFrame:NSMakeRect(0, 4, 20, 20)];
    [deleteButton setBordered:NO];
    [deleteButton setTitle:AWStr("×")];
    [deleteButton setFont:[NSFont systemFontOfSize:15.0]];
    [deleteButton setTarget:self];
    [deleteButton setAction:@selector(deleteClicked:)];
    [deleteButton setToolTip:AWStr("このカードを削除")];
    [self addSubview:deleteButton];
    [deleteButton release];

    // 並べ替えの上下の矢印（× の左）。Mac 標準の小さな上下ボタン（NSStepper）を使う。
    // 値はいつも真ん中の 1 にしておき、押されたら 2（上）か 0（下）になるので、それで向きを知る
    moveStepper = [[NSStepper alloc] initWithFrame:NSMakeRect(0, 2, 13, 20)];
    [[moveStepper cell] setControlSize:NSMiniControlSize];
    [moveStepper setMinValue:0];
    [moveStepper setMaxValue:2];
    [moveStepper setIncrement:1];
    [moveStepper setValueWraps:NO];
    [moveStepper setAutorepeat:NO];
    [moveStepper setIntValue:1];
    [moveStepper setTarget:self];
    [moveStepper setAction:@selector(stepperClicked:)];
    [moveStepper setToolTip:AWStr("このカードを上・下へ移動（上の ≡ や縁をつまんで動かすこともできます）")];
    [self addSubview:moveStepper];
    [moveStepper release];   // self が持つ

    // カードの文字。高さは layoutForWidth: で中身に合わせる
    textView = [[AWTextView alloc] initWithFrame:NSMakeRect(26, 6, 150, 18)];   // 夜に字を細く描けるもの
    [textView setRichText:NO];
    [textView setImportsGraphics:NO];
    [textView setUsesFontPanel:NO];
    [textView setDrawsBackground:NO];
    [textView setFont:[NSFont systemFontOfSize:[AWDocument paneFontSize]]];   // 環境設定の「一覧の文字」
    [textView setContinuousSpellCheckingEnabled:[AWDocument spellCheckEnabled]];   // 本文と同じ設定（作ったときの）
    [textView setAllowsUndo:YES];
    [textView setTextContainerInset:NSMakeSize(0, 0)];
    [textView setVerticallyResizable:NO];
    [textView setHorizontallyResizable:NO];
    [[textView textContainer] setWidthTracksTextView:YES];
    [[textView textContainer] setContainerSize:NSMakeSize(150, FLT_MAX)];
    [textView setString:[card text]];
    [textView setDelegate:(id)self];
    // 文字が変わったら（日本語の変換中の、まだ確定していない文字も含めて）知らせてもらう。
    // textDidChange: は確定したときにしか来ないので、変換中に長くなっても折り返しが追いつかなかった
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];   // 型をはっきり書く
    [center addObserver:self
               selector:@selector(textStorageChanged:)
                   name:NSTextStorageDidProcessEditingNotification
                 object:[textView textStorage]];
    [self addSubview:textView];
    [textView release];

    // 「リンク」ボタン
    linkButton = [[NSButton alloc] initWithFrame:NSMakeRect(24, 0, 44, AW_LINK_ROW_HEIGHT)];
    [linkButton setBezelStyle:NSRoundRectBezelStyle];
    [[linkButton cell] setControlSize:NSMiniControlSize];
    [linkButton setFont:[NSFont systemFontOfSize:AW_LINK_FONT_SIZE]];
    [linkButton setTitle:AWStr("リンク")];
    [linkButton setTarget:self];
    [linkButton setAction:@selector(linkClicked:)];
    [linkButton setToolTip:AWStr("本文で選んだ文章に結びつける（何も選んでいなければ、カーソルのある見出しに結びつける）")];
    [self addSubview:linkButton];
    [linkButton release];

    // 結びつき先の表示（枠のないボタン。クリックで本文へ飛ぶ）
    linkLabel = [[AWThinButton alloc] initWithFrame:NSMakeRect(72, 0, 100, AW_LINK_ROW_HEIGHT)];
    [linkLabel setBordered:NO];
    [[linkLabel cell] setAlignment:NSLeftTextAlignment];
    [[linkLabel cell] setLineBreakMode:NSLineBreakByTruncatingTail];
    [linkLabel setTarget:self];
    [linkLabel setAction:@selector(linkLabelClicked:)];
    [self addSubview:linkLabel];
    [linkLabel release];

    // カードの文字をクリックしても、本文の結びつき先を見せる（入力はカードのまま）
    [(AWTextView *)textView setClickTarget:self action:@selector(textClicked:)];

    [self setLinkText:@"" color:[NSColor grayColor] clickable:NO];
    [self updateTextColor];
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [textView setDelegate:nil];
    [card release];
    [super dealloc];
}

- (AWCard *)card
{
    return card;
}

- (NSTextView *)textView
{
    return textView;
}

// 上から下へ並べるので、座標の向きを上下逆にする（y=0 が上）
- (BOOL)isFlipped
{
    return YES;
}

- (void)setLinkText:(NSString *)text color:(NSColor *)color clickable:(BOOL)clickable
{
    // 前と同じなら何もしない（本文を打つたびにカード欄を描き直さないように）
    NSAttributedString *current = [linkLabel attributedTitle];
    if ([[current string] isEqualToString:text] && [linkLabel isEnabled] == clickable && [current length] > 0
        && [[current attribute:NSForegroundColorAttributeName atIndex:0 effectiveRange:NULL] isEqual:color]) {
        return;
    }
    NSDictionary *attributes = [NSDictionary dictionaryWithObjectsAndKeys:
                                   [NSFont systemFontOfSize:AW_LINK_FONT_SIZE], NSFontAttributeName,
                                   color, NSForegroundColorAttributeName,
                                   nil];
    NSAttributedString *title = [[NSAttributedString alloc] initWithString:text attributes:attributes];
    [linkLabel setAttributedTitle:title];
    [title release];
    [linkLabel setEnabled:clickable];
    [linkLabel setToolTip:clickable ? AWStr("クリックで本文のこの場所へ移動") : nil];
}

- (float)layoutForWidth:(float)width
{
    float left = 26.0;
    float textWidth = width - left - 46.0;   // 右は上下の矢印と × の分あける
    if (textWidth < 40.0) {
        textWidth = 40.0;
    }

    [textView setFrame:NSMakeRect(left, AW_TOP, textWidth, 18)];
    NSLayoutManager *layoutManager = [textView layoutManager];
    NSTextContainer *container = [textView textContainer];
    [layoutManager glyphRangeForTextContainer:container];   // 文字の並べ方を先に計算させる
    float textHeight = NSHeight([layoutManager usedRectForTextContainer:container]);
    if (textHeight < 16.0) {
        textHeight = 16.0;
    }
    // 高さを整数にそろえる。小数のままだと下のカードの位置が画面の点の境目からずれ、
    // 地の濃淡の帯の継ぎ目が細い横線（縞）に見えた（2026-12-18、High Sierra）
    textHeight = ceil(textHeight);
    [textView setFrameSize:NSMakeSize(textWidth, textHeight)];

    // 文字の下に「リンク」ボタンと結びつき先
    float linkY = AW_TOP + textHeight + 4;
    [linkButton setFrameOrigin:NSMakePoint(left - 2, linkY)];
    float labelX = NSMaxX([linkButton frame]) + 4;
    [linkLabel setFrame:NSMakeRect(labelX, linkY, MAX(20.0, width - labelX - 6), AW_LINK_ROW_HEIGHT)];

    float height = linkY + AW_LINK_ROW_HEIGHT + 6;
    [self setFrameSize:NSMakeSize(width, height)];
    [deleteButton setFrameOrigin:NSMakePoint(width - 23.0, AW_TOP - 6)];
    [moveStepper setFrameOrigin:NSMakePoint(width - 39.0, AW_TOP - 5)];
    [[self window] invalidateCursorRectsForView:self];   // ボタンの場所が変わったので、ポインタの形の範囲も作り直す
    return height;
}

// 角の丸い四角の形を作る。
// （bezierPathWithRoundedRect: は 10.5 からなので、Tiger にもある弧の命令で角を描く）
static NSBezierPath *AWRoundedRectPath(NSRect r, float radius)
{
    NSBezierPath *path = [NSBezierPath bezierPath];
    float minX = NSMinX(r), maxX = NSMaxX(r), minY = NSMinY(r), maxY = NSMaxY(r);
    [path moveToPoint:NSMakePoint(minX + radius, minY)];
    [path appendBezierPathWithArcFromPoint:NSMakePoint(maxX, minY) toPoint:NSMakePoint(maxX, maxY) radius:radius];
    [path appendBezierPathWithArcFromPoint:NSMakePoint(maxX, maxY) toPoint:NSMakePoint(minX, maxY) radius:radius];
    [path appendBezierPathWithArcFromPoint:NSMakePoint(minX, maxY) toPoint:NSMakePoint(minX, minY) radius:radius];
    [path appendBezierPathWithArcFromPoint:NSMakePoint(minX, minY) toPoint:NSMakePoint(maxX, minY) radius:radius];
    [path closePath];
    return path;
}

- (void)drawRect:(NSRect)rect
{
    NSRect bounds = [self bounds];
    // 線が半端な位置でにじまないように、0.5 だけ内側を通す
    NSBezierPath *path = AWRoundedRectPath(NSInsetRect(bounds, 0.5, 0.5), 6.0);
    BOOL night = [AWDocument isNightPaper];
    NSColor *base = [AWDocument cardColorFor:AWCardColor([card color])];   // 夜は紺を混ぜた落ち着いた色

    // 上から下へ、ごく薄いグラデーション（上がわずかに明るい）。Tiger には NSGradient が無いので細い帯を重ねる
    [NSGraphicsContext saveGraphicsState];
    [path addClip];
    [[NSGraphicsContext currentContext] setShouldAntialias:NO];   // 帯の継ぎ目をぼかさない（縞にならないように）
    NSColor *top = [base blendedColorWithFraction:(night ? 0.10 : 0.45) ofColor:[NSColor whiteColor]];
    float height = NSHeight(bounds);
    float y;
    for (y = 0; y < height; y += 2.0) {
        [[top blendedColorWithFraction:(y / height) ofColor:base] set];
        NSRectFill(NSMakeRect(0, y, NSWidth(bounds), 2.0));   // y=0 が上（isFlipped）
    }
    // 上の方に、Aqua らしい白いつや（上ほど濃く、下へ消える）
    float glossHeight = MIN(18.0f, height * 0.4f);
    for (y = 0; y < glossHeight; y += 1.0) {
        [[NSColor colorWithCalibratedWhite:1.0 alpha:(night ? 0.06 : 0.35) * (1.0 - y / glossHeight)] set];   // 夜はつやを控えめに
        NSRectFillUsingOperation(NSMakeRect(1, y + 1, NSWidth(bounds) - 2, 1.0), NSCompositeSourceOver);
    }
    [NSGraphicsContext restoreGraphicsState];

    [[base blendedColorWithFraction:0.35 ofColor:(night ? [NSColor blackColor] : [NSColor grayColor])] set];   // 枠は地の色を少し暗くした色
    [path setLineWidth:1.0];
    [path stroke];

    // つまみ（上の真ん中の、短い 3 本線「≡」）。ここをつまんで動かす目印。
    // 前は Aqua の青い玉（画鋲）だったが、目立ちすぎると開発者が言ったので控えめにした（2026-12-18）
    float cx = floorf(NSWidth(bounds) / 2.0f);
    [[base blendedColorWithFraction:0.45 ofColor:(night ? [NSColor whiteColor] : [NSColor darkGrayColor])] set];
    int i;
    for (i = 0; i < 3; i++) {
        NSRectFill(NSMakeRect(cx - 7.0f, 3.0f + i * 3.0f, 14.0f, 1.0f));   // y=0 が上（isFlipped）
    }
}

// control＋クリック（右クリック）でメニューを出す。
// カードの地の部分は NSView のままだと control＋クリックがメニューにならないので、自分で出す
- (void)mouseDown:(NSEvent *)event
{
    if ([event modifierFlags] & NSControlKeyMask) {
        [NSMenu popUpContextMenu:[self menuForEvent:event] withEvent:event forView:self];
        return;
    }
    // カードの縁（文字やボタンのないところ）を押したら、つまんで動かす
    [delegate cardView:self dragWithEvent:event];
}

// 縁の上では、ポインタを「開いた手のひら」にする（つまめることがわかるように）。
// ボタンの上はふつうの矢印のままにする（× の上でも手のひらで押しにくかった。2026-12-18）。
// 範囲が重なるとどちらの形になるか決まらないので、手のひらの範囲からボタンの場所を切り抜いて並べる
- (void)resetCursorRects
{
    NSView *controls[5];
    controls[0] = deleteButton;
    controls[1] = moveStepper;
    controls[2] = checkbox;
    controls[3] = linkButton;
    controls[4] = linkLabel;

    NSRect pieces[64];
    int count = 1, i, j;
    pieces[0] = [self bounds];
    for (i = 0; i < 5; i++) {
        if (controls[i] == nil || [controls[i] isHidden]) {
            continue;
        }
        NSRect cut = NSInsetRect([controls[i] frame], -2.0f, -2.0f);   // まわりも少し矢印にして押しやすく
        NSRect next[64];
        int nextCount = 0;
        for (j = 0; j < count; j++) {
            NSRect r = pieces[j];
            NSRect hit = NSIntersectionRect(r, cut);
            if (NSIsEmptyRect(hit)) {
                if (nextCount < 64) next[nextCount++] = r;
                continue;
            }
            // r から hit を除いた残り（下・上・左・右の帯）
            NSRect band[4];
            band[0] = NSMakeRect(NSMinX(r), NSMinY(r), NSWidth(r), NSMinY(hit) - NSMinY(r));
            band[1] = NSMakeRect(NSMinX(r), NSMaxY(hit), NSWidth(r), NSMaxY(r) - NSMaxY(hit));
            band[2] = NSMakeRect(NSMinX(r), NSMinY(hit), NSMinX(hit) - NSMinX(r), NSHeight(hit));
            band[3] = NSMakeRect(NSMaxX(hit), NSMinY(hit), NSMaxX(r) - NSMaxX(hit), NSHeight(hit));
            int k;
            for (k = 0; k < 4; k++) {
                if (!NSIsEmptyRect(band[k]) && nextCount < 64) next[nextCount++] = band[k];
            }
        }
        for (j = 0; j < nextCount; j++) {
            pieces[j] = next[j];
        }
        count = nextCount;
    }
    NSCursor *hand = [NSCursor openHandCursor];
    for (j = 0; j < count; j++) {
        [self addCursorRect:pieces[j] cursor:hand];
    }
}

- (void)rightMouseDown:(NSEvent *)event
{
    [NSMenu popUpContextMenu:[self menuForEvent:event] withEvent:event forView:self];
}

// 右クリック（control＋クリック）のメニュー
- (NSMenu *)menuForEvent:(NSEvent *)event
{
    NSMenu *menu = [[[NSMenu alloc] initWithTitle:@""] autorelease];
    NSMenuItem *item;
    item = [menu addItemWithTitle:AWStr("上へ移動") action:@selector(moveUpClicked:) keyEquivalent:@""];
    [item setTarget:self];
    item = [menu addItemWithTitle:AWStr("下へ移動") action:@selector(moveDownClicked:) keyEquivalent:@""];
    [item setTarget:self];
    [menu addItem:[NSMenuItem separatorItem]];
    // 色（スティッキーズの色）。小さな色見本を付ける
    NSMenu *colorMenu = [[[NSMenu alloc] initWithTitle:AWStr("色")] autorelease];
    int c;
    for (c = 0; c < AW_CARD_COLOR_COUNT; c++) {
        NSMenuItem *colorItem = [colorMenu addItemWithTitle:AWCardColorName(c)
                                                     action:@selector(colorClicked:) keyEquivalent:@""];
        [colorItem setTarget:self];
        [colorItem setTag:c];
        [colorItem setState:([card color] == c) ? NSOnState : NSOffState];
        NSImage *swatch = [[[NSImage alloc] initWithSize:NSMakeSize(14, 10)] autorelease];
        [swatch lockFocus];
        [AWCardColor(c) set];
        NSRectFill(NSMakeRect(0, 0, 14, 10));
        [[NSColor grayColor] set];
        NSFrameRect(NSMakeRect(0, 0, 14, 10));
        [swatch unlockFocus];
        [colorItem setImage:swatch];
    }
    item = [menu addItemWithTitle:AWStr("色") action:NULL keyEquivalent:@""];
    [menu setSubmenu:colorMenu forItem:item];
    [menu addItem:[NSMenuItem separatorItem]];
    item = [menu addItemWithTitle:AWStr("本文と結びつける") action:@selector(linkClicked:) keyEquivalent:@""];
    [item setTarget:self];
    item = [menu addItemWithTitle:AWStr("結びつきを解除") action:@selector(unlinkClicked:) keyEquivalent:@""];
    [item setTarget:self];
    [menu addItem:[NSMenuItem separatorItem]];
    item = [menu addItemWithTitle:AWStr("削除") action:@selector(deleteClicked:) keyEquivalent:@""];
    [item setTarget:self];
    return menu;
}

- (BOOL)validateMenuItem:(NSMenuItem *)item
{
    if ([item action] == @selector(unlinkClicked:)) {
        return [card isLinked];
    }
    if ([item action] == @selector(moveUpClicked:)) {
        return [delegate cardView:self canMoveBy:-1];   // いちばん上のカードは上へ動かせない
    }
    if ([item action] == @selector(moveDownClicked:)) {
        return [delegate cardView:self canMoveBy:1];
    }
    return YES;
}

// 本文に反映済みのカードは文字を灰色にする（夜は生成りの文字、済みは明るめの灰色）
- (void)updateTextColor
{
    BOOL night = [AWDocument isNightPaper];
    if ([card isDone]) {
        [textView setTextColor:night ? [NSColor colorWithCalibratedRed:0.68 green:0.70 blue:0.75 alpha:1.0]
                                     : [NSColor grayColor]];
    } else {
        [textView setTextColor:[AWDocument paneTextColor]];
    }
    [textView setInsertionPointColor:[AWDocument textColor]];
    [(AWTextView *)textView setThinText:[AWDocument isNightPaper]];   // 夜は字が太って見えないように
    [textView setSelectedTextAttributes:[NSDictionary dictionaryWithObject:[AWDocument selectionColor]
                                                                    forKey:NSBackgroundColorAttributeName]];
}

- (void)applyAppearance
{
    float size = [AWDocument paneFontSize];
    if (fabs([[textView font] pointSize] - size) > 0.1) {
        [textView setFont:[NSFont systemFontOfSize:size]];   // カードの高さは、このあと layoutList で直る
    }
    [self updateTextColor];
    [self setNeedsDisplay:YES];
}

- (void)toggleDone:(id)sender
{
    [card setDone:([checkbox state] == NSOnState)];
    [self updateTextColor];
    [delegate cardViewDoneDidChange:self];
}

- (void)deleteClicked:(id)sender
{
    [delegate cardViewWantsDelete:self];
}

- (void)linkClicked:(id)sender
{
    [delegate cardViewWantsLink:self];
}

- (void)unlinkClicked:(id)sender
{
    [delegate cardViewWantsUnlink:self];
}

- (void)updateMoveButtons
{
    // 上にも下にも動かせない（カードが 1 枚だけ）ときは押せなくする
    [moveStepper setEnabled:([delegate cardView:self canMoveBy:-1] || [delegate cardView:self canMoveBy:1])];
}

- (void)stepperClicked:(id)sender
{
    int value = [moveStepper intValue];
    [moveStepper setIntValue:1];   // 真ん中に戻しておく
    if (value > 1) {
        [delegate cardView:self wantsMoveBy:-1];   // 上の矢印
    } else if (value < 1) {
        [delegate cardView:self wantsMoveBy:1];    // 下の矢印
    }
}

- (void)colorClicked:(id)sender
{
    [card setColor:[sender tag]];
    [self setNeedsDisplay:YES];
    [delegate cardViewColorDidChange:self];
}

- (void)moveUpClicked:(id)sender
{
    [delegate cardView:self wantsMoveBy:-1];
}

- (void)moveDownClicked:(id)sender
{
    [delegate cardView:self wantsMoveBy:1];
}

- (void)linkLabelClicked:(id)sender
{
    [delegate cardViewWantsJump:self];
}

- (void)textClicked:(id)sender
{
    [delegate cardViewWantsQuietJump:self];
}

#pragma mark 文字欄の delegate

// 文字が変わった（変換中も）。並べ直しは文字の処理が終わってから（delegate がひと呼吸おいて行う）
- (void)textStorageChanged:(NSNotification *)notification
{
    [delegate cardViewNeedsLayout:self];
}

- (void)textDidChange:(NSNotification *)notification
{
    [card setText:[textView string]];
    [delegate cardViewTextDidChange:self];
}

// カードの取り消し（⌘Z）は本文とは別にする（原稿が「未保存」にならないように）
- (NSUndoManager *)undoManagerForTextView:(NSTextView *)view
{
    return [delegate cardUndoManager];
}

@end
