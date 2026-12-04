// AWMiniMapView.h
// 本文の右に出す「全体の縮小図」。原稿全体をごく小さく縮めた縦長の図。
//
//   │      ▶ ← ここをクリックすると縮小図を閉じる
//   │━━━━━━ ← 大見出し（細い黒線。夜の配色では生成り）
//   │▬▬▬▬▬▬ ← 段落（薄い帯。長さは 1 行 40 字で数えた行数）
//   │▬▬▬
//   │┌────┐ ← いま本文に見えている範囲（薄い枠）
//   │└────┘
//   │━━━━ ← 中見出し
//
// ・字の形は描かない（段落を帯で描くだけなので、10 万字でも軽い）
// ・帯の絵は 1 回描いたら画像として取っておき、スクロールのたびには「見えている範囲の枠」だけ描き直す
// ・クリック・ドラッグで、その場所へ本文をスクロールする

#import <Cocoa/Cocoa.h>

// 縮小図の幅（ピクセル）
#define AW_MINIMAP_WIDTH 96.0

// 段落 1 つ分の情報
typedef struct {
    unsigned int linesBefore;   // それより前の行数（1 行 40 字で数える）
    unsigned int lineCount;     // この段落の行数（空行は 1）
    unsigned short chars;       // この段落の字数（1 行だけの段落の帯の長さに使う。多ければ頭打ち）
    unsigned short level;       // 見出しの階層（0 なら本文）
} AWMiniMapEntry;

@interface AWMiniMapView : NSView
{
    NSData *entries;          // AWMiniMapEntry の並び
    unsigned int totalLines;  // 全体の行数
    unsigned int visibleFirst, visibleLast;   // 本文に見えている範囲（行）
    NSImage *cache;           // 帯を描いた画像（データか大きさが変わったら作り直す）
    NSColor *paperColor;      // 地の色（本文の紙の色に合わせる）
    BOOL night;               // 夜の配色なら YES
    id delegate;              // クリックされた行を知らせる相手（retain しない）
}

- (void)setDelegate:(id)aDelegate;

// 原稿の形を入れる（入力が止まったあとに呼ぶ）
- (void)setEntries:(NSData *)data totalLines:(unsigned int)lines;

// 本文に見えている範囲（行）を入れる（スクロールのたびに呼ぶ。変わったときだけ描き直す）
- (void)setVisibleFirst:(unsigned int)first last:(unsigned int)last;

// 紙の色が変わったら呼ぶ
- (void)setPaperColor:(NSColor *)color night:(BOOL)isNight;

@end

@interface NSObject (AWMiniMapViewDelegate)
// 縮小図をクリック・ドラッグしたときに呼ばれる（line 行目が本文の真ん中に来るようにスクロールする）
- (void)miniMapView:(AWMiniMapView *)view scrollToLine:(unsigned int)line;
// 縮小図の上の ▶ を押したときに呼ばれる（縮小図を隠す）
- (IBAction)toggleMiniMap:(id)sender;
@end
