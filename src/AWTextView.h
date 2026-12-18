// AWTextView.h
// 本文欄。ふつうの NSTextView に「原稿用紙のマス目を本文の後ろに薄く敷く」機能を足したもの。
//
//   ┌─┬─┬─┬─┬─┐
//   │吾│輩│は│猫│で│   ← 1 字 1 マス（字の大きさの四角）
//   └─┴─┴─┴─┴─┘
//                         ← 行間（マスとマスの間のすき間）
//   ┌─┬─┬─┬─┬─┐
//
// ・マス目は、いま画面に見えている部分だけ描く（長い原稿でも重くならないように）
// ・色は紙の色に混ぜた不透明な色にしておく（透明な色で重ねるより速い）
// ・半角の英数字はマスからずれる（マス目は飾りなので、そこまでは合わせない）

#import <Cocoa/Cocoa.h>

@interface AWTextView : NSTextView
{
    NSColor *gridColor;   // マス目の色（nil ならマス目なし）
    BOOL thinText;        // YES なら文字のなめらか表示（ふちをふくらませる処理）をやめて細く描く
    BOOL usesPaper;       // 本文欄（紙の色を塗る）なら YES。setGridColor: を呼ぶと YES になる（カードの文字欄は NO）
    BOOL drawingText;     // 文字を描いている最中（このあいだは「すき間なく塗る部品」と名乗らない）
    float bottomPadding;  // 本文の下に足す余白（タイプライター風スクロールで、最後の行も画面の真ん中まで上げられるように）
    BOOL vertical;        // 縦書きで書いているとき YES（10.7 以降だけ）
    id clickTarget;       // ただのクリック（選ばずに押して離した）を知らせる先（カードの文字欄で使う。retain しない）
    SEL clickAction;
}

// マス目の色を決める（nil でマス目なし）。紙の色を変えたときも呼ぶ
- (void)setGridColor:(NSColor *)color;

// 暗い地に明るい字（夜の配色）のときに YES にする。
// Mac OS X の文字のなめらか表示は字のふちを少しふくらませるので、暗い地では字が太って見えるため
- (void)setThinText:(BOOL)flag;

// 本文の下に足す余白（0 で無し）。タイプライター風スクロールのときに、見えている高さの半分を足す
- (void)setBottomPadding:(float)padding;
- (float)bottomPadding;

// 縦書きで書けるか（Mac OS X 10.7 以降だけ YES。Tiger〜10.6 では NO）
+ (BOOL)canWriteVertically;

// 縦書き（YES）／横書き（NO）にする。縦書きにできない OS では何もしない。
// 縦書きのあいだ、この欄の中の座標は 90 度回る：行の位置（y）は右から左へ、行の中の位置（x）は上から下へ進む
- (void)setWritesVertically:(BOOL)flag;
- (BOOL)writesVertically;

// 縦書きで本文欄の幅が変わる前後に呼び、見ている場所（右の端からの距離）を保つ
- (float)distanceFromVisibleRightEdge;
- (void)keepDistanceFromRightEdge:(float)fromRight;

// 文字を選ばずにクリックしたら、target に action を送る（カードの文字をクリックしたら本文の結びつき先を見せるため）
- (void)setClickTarget:(id)target action:(SEL)action;

@end

// 本文欄のスクロールビュー。縦書きのとき、本文の左右に紙の色の余白（sideMargin）を常に残す。
// （本文欄の中の余白だけだと、スクロールした途中では行が欄の右の端で切れて、余白が無いように見えた。2026-12-18）
@interface AWTextScrollView : NSScrollView
{
    float sideMargin;   // 左右の余白（0 なら無し。横書きでは 0）
}
- (void)setSideMargin:(float)margin;
- (float)sideMargin;
@end
