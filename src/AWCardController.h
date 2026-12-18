// AWCardController.h
// 真ん中のカード欄（付箋）を管理するクラス。
// 原稿のカードをすべて常に表示し、追加・編集・削除・本文との結びつけ・本文への移動を受け持つ。
//
//  ┌ カード（3 枚）      追加＋ ┐  ← 上の帯（AWPaneHeader）
//  │ ┌───────────────┐ │
//  │ │☐ 新商品、この部分を強調  × │ │
//  │ │ [リンク] → 2.1 概要「…」 │ │
//  │ └───────────────┘ │
//  │ ┌───────────────┐ │
//  │ │☐ ここは異論があっても…  × │ │
//  │ │ [リンク] 本文と結びついて… │ │
//  │ └───────────────┘ │
//  └─────────────────────┘

#import <Cocoa/Cocoa.h>

@class AWDocument;
@class AWPaneHeader;
@class AWCardController;

// delegate（AWWindowController）が持つメソッド
@interface NSObject (AWCardControllerDelegate)
- (NSString *)cardControllerText:(AWCardController *)controller;         // 本文
- (NSArray *)cardControllerHeadings:(AWCardController *)controller;      // 見出し（本文の順）
- (NSRange)cardControllerSelection:(AWCardController *)controller;       // 本文の選択範囲
- (void)cardController:(AWCardController *)controller jumpToRange:(NSRange)range;
- (void)cardController:(AWCardController *)controller showRange:(NSRange)range;   // 本文をそこへ動かすが、入力は移さない
- (void)cardControllerDidChangeCards:(AWCardController *)controller;     // 枚数やチェックが変わった
@end

@interface AWCardController : NSObject
{
    NSView *pane;                 // カード欄全体（AWWindowController が retain している）
    AWPaneHeader *header;         // 上の帯：「カード（3 枚）」と 「追加＋」ボタン
    NSScrollView *scrollView;
    NSView *listView;             // カードを縦に並べる面
    NSMutableArray *cardViews;    // listView に並べたカード
    NSMutableArray *retiredViews; // 表示から外したカード（日本語入力が忘れるまで少し残しておく）

    AWDocument *document;         // retain しない
    id delegate;                  // retain しない
    NSUndoManager *undoManager;   // カードの文字の取り消し用
    BOOL savePending;             // 保存待ちのとき YES
}

- (NSView *)makeCardPaneWithFrame:(NSRect)frame;

- (void)setDocument:(AWDocument *)aDocument;
- (void)setDelegate:(id)aDelegate;

// 本文が変わったあとに呼ぶ。各カードの結びつき先の表示を更新する
- (void)refreshLinks;

// 見出し一覧を作り直したときに呼ぶ。oldHeadings と newHeadings（どちらも本文の順の AWHeading）を
// 同じ番号どうしで比べ、経路（名前）が変わった見出しに結びついたカードを新しい経路に付け替える
- (void)remapLinksFromHeadings:(NSArray *)oldHeadings toHeadings:(NSArray *)newHeadings;

// 保存待ちのカードがあればすぐ保存する（ウインドウを閉じるときに呼ぶ）
- (void)flushPendingSave;
- (void)detach;

// 紙の色（夜かどうか）が変わったら呼ぶ
- (void)applyAppearance;

@end
