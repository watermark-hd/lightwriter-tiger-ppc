// AWDocument.h
// 1 つの原稿ファイル（.txt）を表すクラス。開く・保存・自動バックアップを担当する。
// 本文は NSTextStorage（文字と書式を入れておく入れ物）で持ち、
// 画面側（AWWindowController）がそれを表示する。

#import <Cocoa/Cocoa.h>

// 設定（NSUserDefaults）の名前
#define AW_KEY_FONT_NAME        @"AWFontName"        // フォントの名前（例：HiraMinPro-W3）
#define AW_KEY_FONT_SIZE        @"AWFontSize"        // 文字の大きさ（ポイント）
#define AW_KEY_LINE_SPACING     @"AWLineSpacing"     // 行間（行と行のすき間、ポイント）
#define AW_KEY_LETTER_SPACING   @"AWLetterSpacing"   // 字間（字と字のすき間、ポイント）
#define AW_KEY_BACKUP_INTERVAL  @"AWBackupInterval"  // 自動バックアップの間隔（秒）
#define AW_KEY_PAPER_COLOR      @"AWPaperColor"      // 紙の色（0 白、1 生成り、2 薄緑、3 夜＝紺の地に生成りの文字）
#define AW_KEY_TEXT_MARGIN      @"AWTextMargin"      // 本文の余白（0 狭い、1 ふつう、2 広い）
#define AW_KEY_GRID_LINES       @"AWGridLines"       // 本文の後ろの原稿用紙のマス目（0 なし、1 薄茶、2 薄緑）
#define AW_KEY_PANE_FONT        @"AWPaneFontSize"    // 見出し一覧・原稿一覧・カードの字の大きさ（0 標準、1 大きめ、2 もっと大きく、3 特大）
#define AW_KEY_PAGE_EDGES       @"AWPageEdges"       // 右端に重なった紙を描く（10.10 以降だけ）
#define AW_KEY_SPELL_CHECK      @"AWSpellCheck"      // 入力中にスペルチェック（英語の表示では最初からオン）

// フォント・行間の設定が変わったときに送られる知らせ
extern NSString *AWTextAttributesDidChangeNotification;
// 紙の色・余白が変わったときに送られる知らせ
extern NSString *AWAppearanceDidChangeNotification;
// カードをファイルから読み直したときに送られる知らせ（object は書類）
extern NSString *AWCardsDidReloadNotification;

@class AWCardStore;

@interface AWDocument : NSDocument
{
    AWCardStore *cardStore;         // この原稿のカード（「原稿名.txt.cards」に保存）
    BOOL cardsLoadFailed;           // カードのファイルが読めなかったら YES（知らせるため）
    NSTextStorage *textStorage;
    BOOL openedAsShiftJIS;          // Shift_JIS で読み込んだら YES（保存時 UTF-8 になる旨を知らせる）
    NSTimeInterval openStartTime;   // 速度テスト用：読み込みを始めた時刻
    NSTimer *backupTimer;           // 自動バックアップ用のタイマー
    BOOL changedSinceBackup;        // 前回のバックアップの後に本文が変わったら YES
}

// 本文の書式（フォント・行間）。設定から作る
+ (NSDictionary *)defaultTextAttributes;
// 設定を変えたあとに呼ぶ。書式を作り直し、開いているウインドウに知らせる
+ (void)textAttributesDidChange;

// 紙の色と本文の余白（環境設定の値から）
+ (NSColor *)paperColor;
// 夜の配色（紺の地）なら YES
+ (BOOL)isNightPaper;

// 入力中にスペルチェックをするか（「編集 ＞ スペル」で切り替える）
+ (BOOL)spellCheckEnabled;
// 本文の文字の色（ふだんは黒、夜は生成り）
+ (NSColor *)textColor;
// 選んだ文字の背景の色（夜は少し明るい紺。ふだんは OS の色）
+ (NSColor *)selectionColor;

// 見出し一覧・カード欄・上の帯の色（夜は紺の濃さを少しずつ変える。ふだんは今までの白・灰色）
+ (NSColor *)outlineBackgroundColor;   // 見出し一覧の地
+ (NSColor *)paneTextColor;            // 見出し一覧の文字
+ (float)paneFontSize;                  // 見出し一覧・原稿一覧・カードの字の大きさ（ポイント）
+ (NSColor *)cardPaneColor;            // カード欄の地
+ (NSColor *)headerColor;              // 上の帯の地
+ (NSColor *)headerLineColor;          // 上の帯の下の線
+ (NSColor *)headerTextColor;          // 上の帯の題名
// ウインドウの枠・仕切り・下の欄の地（AWFrameView を使う 10.10 以降だけ）
+ (NSColor *)frameColor;
+ (NSColor *)frameLineColor;           // 枠と欄の境目の細い線
+ (NSColor *)frameTextColor;           // 下の欄の文字
// カードの地：夜はカードの色に紺を混ぜて落ち着かせる
+ (NSColor *)cardColorFor:(NSColor *)dayColor;

// 夜の紙の色のとき、字が太って見えないよう「なめらか表示」を止めて描く（本文欄の AWTextView と同じ）。
// 使い方：BOOL thin = AWBeginThinText(); [super drawRect:rect]; AWEndThinText(thin);
BOOL AWBeginThinText(void);
void AWEndThinText(BOOL began);
+ (NSSize)textInset;
// 原稿用紙のマス目の色（紙の色に混ぜたもの）。マス目なしなら nil
+ (NSColor *)gridColor;
// 紙の色・余白を変えたあとに呼ぶ（開いているウインドウに知らせる。本文の並べ直しはしないので軽い）
+ (void)appearanceDidChange;

- (NSTextStorage *)textStorage;

- (AWCardStore *)cardStore;
// カードを変えたら呼ぶ。原稿の置き場所が決まっていればすぐ保存する
// （まだ保存していない原稿は、原稿を保存したときに一緒に保存する）
- (void)cardsDidChange;

@end
