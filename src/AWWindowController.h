// AWWindowController.h
// 原稿 1 つ分のウインドウを組み立てて管理するクラス。
//
//  ┌────────┬──────────┬────────────────┐
//  │見出し一覧│ カード欄   │ 本文              │  ← NSSplitView で 3 つに分ける
//  ├────────┴──────────┴────────────────┤
//  │[見出し][カード] 全体 12,345字 ／ …           │  ← 下の欄（左端は欄の表示切り替え）
//  └────────────────────────────────────┘

#import <Cocoa/Cocoa.h>

@class AWOutlineController;
@class AWCardController;
@class AWFocusWindow;
@class AWFocusInfoView;
@class AWMiniMapView;

@interface AWWindowController : NSWindowController
{
    NSSplitView *splitView;
    NSView *outlinePane;      // 見出し一覧（隠すときに外すので retain しておく）
    NSView *cardPane;         // カード欄（中身は AWCardController が作る）
    NSView *textPane;         // 本文欄（スクロールする本文と、右の全体の縮小図を並べた入れ物）
    NSScrollView *textScroll; // 本文のスクロールビュー（textPane が持っているので retain しない）
    AWMiniMapView *miniMap;   // 全体の縮小図（textPane が持っているので retain しない）
    NSButton *miniMapButton;  // タイトルバーの右の「全体」ボタン（ウインドウの枠が持っている）
    BOOL miniMapVisible;      // 縮小図を出すなら YES
    NSMutableData *miniMapEntries;   // 縮小図に渡す段落の情報（ページ数の表と一緒に作る）
    NSTextView *textView;     // 本文欄（スクロールビューが持っているので retain しない）
    NSTextField *statusField; // 下の欄の文字
    NSButton *outlineToggle;  // 下の欄の「見出し」ボタン（押すと見出し一覧の表示／非表示）
    NSButton *cardToggle;     // 下の欄の「カード」ボタン

    AWOutlineController *outlineController;
    AWCardController *cardController;
    NSTimer *outlineTimer;    // 入力が止まってから見出しを更新するためのタイマー

    BOOL outlineVisible;
    BOOL cardVisible;
    float outlineWidth;
    float cardWidth;
    BOOL layingOut;           // 欄の配置を計算している間は YES

    unsigned int totalCount;  // 全体の文字数（見出しの更新と同時に数える）
    NSMutableData *pageTable; // ページ番号の計算用：段落ごとの「始まりの位置」と「そこまでの行数」
    unsigned int totalPages;  // 全体のページ数（40 字 × 30 行で 1 ページ）

    NSFont *regularFont;      // 本文の文字（環境設定のフォント）
    NSFont *boldFont;         // 見出し行の文字（上の太字版）

    // 日記モード（日記フォルダの日のファイルを開いたとき）
    BOOL diaryMode;
    NSArray *diaryHeadings;   // 見出し一覧に出す日記の目次（月と日）
    BOOL switchingFile;       // ほかの日へ切り替え中は YES（二重に切り替えないため）
    NSButton *addHeadingButton;        // 見出し一覧の帯の「追加＋」（日記では隠す）
    NSSegmentedControl *modeControl;   // 下の欄の右端の「文章｜日記」
    int pendingMode;          // 切り替え先（0 が文章、1 が日記）。保存が終わるのを待つ間に覚えておく
    int exportFormat;         // 書き出す形式（0 が Word、1 が RTF、2 が原稿用紙 PDF）。書き出しの画面を出している間だけ使う
    NSPopUpButton *exportLayoutPopup;  // 書き出しの画面の「体裁」（画面を出している間だけ使う）
    NSPopUpButton *exportFontPopup;    // 書き出しの画面の「フォント」
    NSButton *exportHeadingsCheck;     // 「見出しも書き出す」
    NSButton *exportBreakCheck;        // 「大見出しの前で改ページ」
    NSButton *exportFullWidthCheck;
    NSButton *exportRubyCheck;         // 「《》のルビをふりがなにする」
    NSProgressIndicator *goalBar;      // 下の欄の、目標字数までの青い進み具合の線
    NSTextField *goalLabel;            // 「12,345 / 20,000字」
    NSPanel *goalPanel;                // 「目標字数…」の小さな画面（出している間だけ）
    NSPopUpButton *goalTypePopup;
    NSTextField *goalCountField;
    AWFocusWindow *focusWindow;        // 集中モードの、画面いっぱいのウインドウ（集中モードの間だけ）
    AWFocusInfoView *focusInfo;        // その上の帯（字数・時計・電池）
}

- (NSTextView *)textView;

// メニューから呼ばれる
- (IBAction)toggleOutlinePane:(id)sender;
- (IBAction)toggleCardPane:(id)sender;
// 「表示 ＞ 全体の縮小図」。本文の右の縮小図を表示／隠す
- (IBAction)toggleMiniMap:(id)sender;

// 「書式」メニューから呼ばれる。カーソルのある行を見出しにする（sender の tag が階層 1〜3、0 なら見出しをやめる）
- (IBAction)setHeadingLevel:(id)sender;

// 「書式」メニューから呼ばれる（日記だけ）。今日のページを開く
- (IBAction)insertToday:(id)sender;

// 「ファイル ＞ Word 形式で書き出す…」。体裁などを選んで .docx に書き出す
- (IBAction)exportWord:(id)sender;

// 「ファイル ＞ RTF 形式で書き出す…」。Word 2004 など古いワープロ向け
- (IBAction)exportRTF:(id)sender;

// 「ファイル ＞ 原稿用紙（PDF）で書き出す…」と「原稿用紙で今の章をプレビュー」
- (IBAction)exportGenkoPDF:(id)sender;
- (IBAction)previewGenko:(id)sender;

// 「表示 ＞ 集中モード」。画面いっぱいに本文だけを出す／元に戻す（Esc でも戻る）
- (IBAction)toggleFocusMode:(id)sender;
- (BOOL)isInFocusMode;

// 「書式 ＞ 目標字数…」。この原稿の目標字数（以上／以内）を決める
- (IBAction)setGoal:(id)sender;

// 日記で、このウインドウに別の日のファイルを出す（今の日は保存して閉じる）
- (void)showDiaryFile:(NSString *)path;

@end
