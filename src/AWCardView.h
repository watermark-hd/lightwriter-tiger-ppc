// AWCardView.h
// カード（付箋）1 枚分の見た目。シンプルな四角（影やアニメーションは使わない）。
//
//  ┌─────────────≡──────────────┐  ← つまみ（ここや縁をつまんで並べ替える）
//  │☐ 取引先には販路に対する利点を強調  × │
//  │ [リンク] → 2.3 販路「御社の東北支店…」│  ← カードのどこをクリックしても本文の結びつき先へ飛ぶ
//  └──────────────────────────┘
//  右クリック（control＋クリック）で「上へ移動」「下へ移動」「結びつきを解除」「削除」

#import <Cocoa/Cocoa.h>

@class AWCard;
@class AWCardView;

// delegate（AWCardController）が持つメソッド
@interface NSObject (AWCardViewDelegate)
- (void)cardViewTextDidChange:(AWCardView *)cardView;
- (void)cardViewDoneDidChange:(AWCardView *)cardView;
- (void)cardViewWantsDelete:(AWCardView *)cardView;
- (void)cardViewWantsLink:(AWCardView *)cardView;
- (void)cardViewWantsUnlink:(AWCardView *)cardView;
- (void)cardViewWantsJump:(AWCardView *)cardView;
- (void)cardViewWantsQuietJump:(AWCardView *)cardView;   // カードの文字をクリックした：入力はカードのまま、本文の結びつき先を見せる
- (NSUndoManager *)cardUndoManager;
- (void)cardView:(AWCardView *)cardView wantsMoveBy:(int)delta;    // -1 で上へ、+1 で下へ
- (BOOL)cardView:(AWCardView *)cardView canMoveBy:(int)delta;
- (void)cardView:(AWCardView *)cardView dragWithEvent:(NSEvent *)event;
- (void)cardViewColorDidChange:(AWCardView *)cardView;
- (void)cardViewNeedsLayout:(AWCardView *)cardView;   // 文字の量が変わった（変換中も）。高さを計り直してほしい   // カードの縁をつまんで動かし始めた
@end

// カードの色の数と名前（右クリックの「色」に並べる）
#define AW_CARD_COLOR_COUNT 6
NSColor *AWCardColor(int index);
NSString *AWCardColorName(int index);

@interface AWCardView : NSView
{
    AWCard *card;
    NSTextView *textView;     // カードの文字（自分が持っているので retain しない）
    NSButton *checkbox;
    NSButton *deleteButton;
    NSStepper *moveStepper;   // 右上の上下の矢印（Aqua の小さな上下ボタン）。押すとカードが上・下へ動く
    NSButton *linkButton;     // 「リンク」：本文の選択範囲（またはカーソルの見出し）に結びつける
    NSButton *linkLabel;      // 結びつき先の表示。クリックで本文へ飛ぶ
    id delegate;              // retain しない
}

- (id)initWithCard:(AWCard *)aCard delegate:(id)aDelegate;

- (AWCard *)card;
- (NSTextView *)textView;

// 結びつき先の表示を変える（clickable が NO ならクリックしても飛ばない）
- (void)setLinkText:(NSString *)text color:(NSColor *)color clickable:(BOOL)clickable;

// 上下の矢印を、動かせないときは押せないようにする（並べ終わったあとに呼ぶ）
- (void)updateMoveButtons;

// 幅を決めて中身を並べ、カードの高さを返す
- (float)layoutForWidth:(float)width;

// 紙の色（夜かどうか）が変わったら呼ぶ
- (void)applyAppearance;

@end
