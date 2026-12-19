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
@class AWVerticalView;
@class AWFileListController;
@class AWPaneHeader;
@class AWQuickOpen;
@class AWFocusHighlighter;
@class AWFrameView;
@class AWCardStore;

@interface AWWindowController : NSWindowController
{
    NSSplitView *splitView;
    AWFrameView *frameView;   // 10.10 以降の枠と重なった紙（古い OS では nil）
    NSView *outlinePane;      // 見出し一覧（隠すときに外すので retain しておく）
    NSView *cardPane;         // カード欄（中身は AWCardController が作る）
    NSView *textPane;         // 本文欄のスクロールビュー
    NSTextView *textView;     // 本文欄（スクロールビューが持っているので retain しない）
    NSTextField *statusField; // 下の欄の文字
    NSButton *outlineToggle;  // 下の欄の「見出し」ボタン（押すと見出し一覧の表示／非表示）
    NSButton *cardToggle;     // 下の欄の「カード」ボタン

    AWOutlineController *outlineController;
    AWCardController *cardController;
    AWCardStore *namesStore;  // 見出しの短い名前を読み込んだ相手（原稿を読み直すと新しくなるので、それで気づく）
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
    AWVerticalView *readingView;       // 「縦書きで読む」の画面（読んでいる間だけ。本文欄の場所に入れる）

    // 左の欄の「見出し｜原稿」の切り替え（2026-12-15）
    AWFileListController *fileListController;  // 原稿一覧（同じフォルダの原稿）
    NSView *headingList;               // 見出し一覧のスクロールビュー（左の欄が持つ）
    NSView *fileList;                  // 原稿一覧のスクロールビュー（左の欄が持つ）
    AWPaneHeader *leftHeader;          // 左の欄の上の帯
    NSSegmentedControl *leftModeControl; // 帯の「見出し｜原稿」
    NSButton *newFileButton;           // 帯の「新規＋」（原稿一覧のときだけ出す）
    int leftMode;                      // 0 が見出し一覧、1 が原稿一覧
    NSPanel *newFilePanel;             // 「新しい原稿」の名前を聞く小さな画面（出している間だけ）
    NSTextField *newFileField;
    AWQuickOpen *quickOpen;            // 「原稿をすばやく開く」の画面（出している間だけ）
    AWFocusHighlighter *focusHighlighter; // 「フォーカス」：今の文・段落だけを濃くする（2026-12-16）
}

- (NSTextView *)textView;

// メニューから呼ばれる
- (IBAction)toggleOutlinePane:(id)sender;   // 左の欄（見出し一覧・原稿一覧）の表示／非表示（下の「一覧」ボタン）
- (IBAction)toggleCardPane:(id)sender;

// 「表示 ＞ 見出し一覧」（⌘⌥1）と「表示 ＞ 原稿一覧」（⌘⌥3）。
// 左の欄をその一覧にして出す。もうその一覧が出ていれば左の欄を隠す
- (IBAction)showHeadingList:(id)sender;
- (IBAction)showFileList:(id)sender;

// 「ファイル ＞ 新しい原稿…」：原稿一覧のフォルダに新しい原稿を作って開く
- (IBAction)newManuscript:(id)sender;
// 「ファイル ＞ 原稿をすばやく開く…」（⌘⇧O）
- (IBAction)openQuickly:(id)sender;

// 原稿一覧に並べるフォルダ（今の原稿のフォルダ。まだ保存していなければ前回の原稿のフォルダか「書類」）
- (NSString *)manuscriptFolder;
// このウインドウに別の原稿を出す（今の原稿は保存して閉じる）
- (void)openManuscript:(NSString *)path;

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

// 「編集 ＞ スペル ＞ 入力中にスペルチェック」。オン・オフを切り替えて覚えておく
- (IBAction)toggleSpellChecking:(id)sender;
- (BOOL)isInFocusMode;

// 「表示 ＞ フォーカス ＞ しない／今の文／今の段落」（sender の tag が AW_FOCUS_NONE など）
- (IBAction)setFocusMode:(id)sender;
// 「表示 ＞ タイプライター風スクロール」。打っている行をいつも画面の真ん中に置く
- (IBAction)toggleTypewriter:(id)sender;
- (IBAction)toggleVerticalLayout:(id)sender;   // 縦書きで書く（10.7 以降だけ）
- (IBAction)setVerticalChars:(id)sender;       // 縦書きの 1 行の字数（tag が字数。0 は制限しない）

// 「表示 ＞ 縦書きで読む」。本文欄の場所に、文庫本のような縦書きのページを出す／横書きに戻る（Esc でも戻る）
- (IBAction)toggleVerticalReading:(id)sender;

// 「書式 ＞ 目標字数…」。この原稿の目標字数（以上／以内）を決める
- (IBAction)setGoal:(id)sender;

// 日記で、このウインドウに別の日のファイルを出す（今の日は保存して閉じる）
- (void)showDiaryFile:(NSString *)path;

// 一覧の更新を待っている間なら、すぐ更新する（原稿を保存するとき、カードと短い名前を今の見出しに合わせるため）
- (void)flushHeadings;

@end
