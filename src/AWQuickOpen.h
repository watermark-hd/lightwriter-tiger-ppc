// AWQuickOpen.h
// 「ファイル ＞ 原稿をすばやく開く…」（⌘⇧O）の小さな画面。
// 名前の一部を打つと候補が絞られ、↑↓ で選んで Return で開く（Esc でやめる）。
//
//  ┌ 原稿をすばやく開く ─────────────┐
//  │ [春              ]               │
//  │  小説・春の章                      │
//  │  春の企画書        — 仕事         │ ← 別のフォルダの原稿はフォルダ名を薄く添える
//  │                [キャンセル] [開く]  │
//  └─────────────────────────┘
//
// 候補：今の原稿と同じフォルダの原稿 ＋ 最近使った原稿（「ファイル ＞ 開く」の履歴）。
// 原稿のウインドウにシート（ウインドウの上から出る小さな画面）として出す。

#import <Cocoa/Cocoa.h>

@class AWQuickOpen;

@interface NSObject (AWQuickOpenDelegate)
// 原稿が選ばれた（path）か、やめた（path が nil）
- (void)quickOpen:(AWQuickOpen *)quickOpen didChoosePath:(NSString *)path;
@end

@interface AWQuickOpen : NSObject
{
    NSPanel *panel;
    NSTextField *searchField;
    NSTableView *tableView;
    NSArray *candidates;      // 候補のすべて（場所）
    NSArray *matches;         // 打った文字で絞ったもの
    NSString *folder;         // 今の原稿のフォルダ（ほかのフォルダの原稿だけ、フォルダ名を添える）
    id delegate;              // retain しない
}

// 候補を集める：folder の原稿 ＋ 最近使った原稿（日記の日のファイル・今の原稿 currentPath は除く）
+ (NSArray *)candidatesForFolder:(NSString *)aFolder currentPath:(NSString *)currentPath;

- (id)initWithCandidates:(NSArray *)paths folder:(NSString *)aFolder;
- (void)setDelegate:(id)aDelegate;
// window の上にシートとして出す
- (void)beginSheetForWindow:(NSWindow *)window;

@end
