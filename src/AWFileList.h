// AWFileList.h
// 左の欄の「原稿」一覧。今の原稿と同じフォルダにある原稿（.txt・.md など）を並べる。
//
//  ┌ [見出し｜原稿]     新規＋ ┐
//  │  企画書                    │
//  │  小説・春の章  ← 今の原稿は太字│
//  │  メモ.md                   │
//
// ・本文は 1 原稿 1 ファイルのまま。「プロジェクト」のような専用のファイルは作らない
//   （フォルダの中身をそのまま並べるだけ。Finder で増やした原稿もそのまま出る）
// ・クリック（または Return）で、delegate（AWWindowController）にその原稿を開くよう頼む
// ・右クリックで並べ方（名前順／書いた順）を選べる。並べ方は設定に覚えておく

#import <Cocoa/Cocoa.h>

#define AW_KEY_FILE_SORT_BY_DATE  @"AWFileListSortByDate"   // YES なら新しく書いた順、NO なら名前順

@class AWFileListController;

// delegate が持つメソッド
@interface NSObject (AWFileListControllerDelegate)
// 原稿が選ばれた（クリックか Return）
- (void)fileList:(AWFileListController *)controller didChoosePath:(NSString *)path;
@end

@interface AWFileListController : NSObject
{
    NSTableView *tableView;   // スクロールビューが持っているので retain しない
    NSString *folder;         // 並べているフォルダ
    NSString *currentPath;    // 今の原稿（太字にする）
    NSArray *paths;           // 一覧に出している原稿の場所
    NSSet *sameTitles;        // 拡張子を取ると同じ名前になるもの（第1章.txt と 第1章.md など）。これだけは拡張子も出す
    id delegate;              // retain しない
}

// 原稿として一覧に出すファイルか（.txt・.text・.md・.markdown。隠しファイルは出さない）
+ (BOOL)isManuscriptPath:(NSString *)path;
// フォルダの原稿を、設定の並べ方で並べて返す
+ (NSArray *)manuscriptPathsInFolder:(NSString *)aFolder;
// 一覧に出す名前（拡張子を取ったもの）
+ (NSString *)titleOfPath:(NSString *)path;

// 一覧の画面（スクロールビュー入り）を作って返す
- (NSScrollView *)makeListWithFrame:(NSRect)frame;
- (void)setDelegate:(id)aDelegate;

// 並べるフォルダと今の原稿を決めて、一覧を作り直す（currentPath は nil でもよい）
- (void)setFolder:(NSString *)aFolder currentPath:(NSString *)aPath;
- (NSString *)folder;
// 一覧を読み直す（Finder で原稿が増えた・消えたときなど）
- (void)reload;

// 紙の色（夜かどうか）が変わったら呼ぶ
- (void)applyAppearance;
// ウインドウを閉じるときに呼ぶ
- (void)detach;

@end
