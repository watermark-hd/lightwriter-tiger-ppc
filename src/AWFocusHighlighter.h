// AWFocusHighlighter.h
// 「フォーカス」：カーソルのある文（または段落）だけを濃く、ほかの字を薄く描く（iA Writer の Focus に似た機能）。
//
//   春の朝だった。窓を開けると、風が入ってきた。まだ少し冷たい。
//   ^^^^^^^^^^^^^^ ← 薄い  ^^^^^^^^^^^^^^^^^^^^ ← 濃い（カーソルのある文） ^^^^ ← 薄い
//
// ・本文の書式は変えない。NSLayoutManager の「一時的な書式」（表示だけの色。10.0 から使える）で薄くする
//   → ファイルにも取り消し（⌘Z）の記録にも残らない
// ・薄くするのは、いま画面に見えている部分のまわりだけ（長い原稿でも、打つたびの処理を小さくするため）。
//   スクロールしたら update を呼んで付け直す
// ・文の区切りは「。！？」「!?」と、空白か行末の前の「.」。閉じかっこ（」』）など）は前の文に含める

#import <Cocoa/Cocoa.h>

#define AW_FOCUS_NONE       0
#define AW_FOCUS_SENTENCE   1
#define AW_FOCUS_PARAGRAPH  2

#define AW_KEY_FOCUS_MODE   @"AWFocusMode"   // 0 しない、1 今の文、2 今の段落

@interface AWFocusHighlighter : NSObject
{
    NSTextView *textView;     // retain しない（本文欄のほうが長く生きる）
    int mode;
    NSRange appliedRange;     // 一時的な色を付けた範囲（次に付け直すとき、ここを消す）
    NSRange focusRange;       // 前回、濃くした範囲
}

// string の selection を含む文（mode が段落なら段落）の範囲。ほかの機能でも使えるよう独立させておく
+ (NSRange)focusRangeInString:(NSString *)string selection:(NSRange)selection mode:(int)aMode;

- (id)initWithTextView:(NSTextView *)aTextView;
- (void)setMode:(int)aMode;
- (int)mode;
// カーソルが動いた・字が変わった・スクロールした・紙の色が変わったときに呼ぶ
- (void)update;
// 色を付け直す（紙の色が変わったとき。前と同じ範囲でも付け直す）
- (void)refresh;
// ウインドウを閉じるときに呼ぶ
- (void)detach;

@end
