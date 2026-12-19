// AWOutlineController.h
// 左側の見出し一覧（NSOutlineView）の中身を管理するクラス。
// ・見出しの木を表示する
// ・本文を書き換えて一覧を作り直しても、折りたたんだ章は折りたたんだままにする
// ・見出しが選ばれたら、delegate（AWWindowController）に知らせる
// ・ダブルクリックで、一覧にだけ出す「短い名前」を付けられる（本文は変わらない。保存は delegate が行う）

#import <Cocoa/Cocoa.h>

@class AWHeading;
@class AWOutlineController;
@class AWHeadingNames;

// delegate が持つメソッド
@interface NSObject (AWOutlineControllerDelegate)
// 見出しが選ばれた。focusText が YES ならクリックされたので、本文欄に入力を移す
- (void)outlineController:(AWOutlineController *)controller
         didChooseHeading:(AWHeading *)heading
                focusText:(BOOL)focusText;
// 一覧で見出しの名前が書き換えられた（空なら、本文の見出しの表示に戻す）
- (void)outlineController:(AWOutlineController *)controller
            renameHeading:(AWHeading *)heading
                       to:(NSString *)newTitle;
@end

@interface AWOutlineController : NSObject
{
    NSOutlineView *outlineView;   // スクロールビューが持っているので retain しない
    NSArray *headings;            // 一覧に出すすべての見出し（日記ではほかの月の見出しも入る）
    NSArray *localHeadings;       // そのうち、今の本文の見出しだけ（本文の順）
    NSArray *rootHeadings;        // いちばん上の階層の見出し
    AWHeadingNames *names;        // 見出しの短い名前
    NSMutableSet *collapsedPaths; // 折りたたまれている見出しの経路
    BOOL ignoreEvents;            // プログラムから選択や開閉をしている間は YES
    BOOL renaming;                // ダブルクリックで名前を変えている間は YES
    id delegate;                  // retain しない
}

// 見出し一覧の画面（スクロールビュー入り）を作って返す
- (NSScrollView *)makeOutlinePaneWithFrame:(NSRect)frame;

- (void)setDelegate:(id)aDelegate;

// 見出しの配列（AWOutlineParser の結果）を受け取って表示し直す
// （日記では、ほかの月の見出し＝filePath があるもの、も混ぜて渡す）
- (void)setHeadings:(NSArray *)newHeadings;
// 今の本文の見出しだけを返す（ほかの月の見出しは入らない）
- (NSArray *)headings;

// ファイルから読んだ短い名前を渡す（次の setHeadings: で見出しに付く）
- (void)loadHeadingNames:(NSArray *)entries;
// 今の短い名前を、保存する形で返す
- (NSArray *)headingNameEntries;
// 見出しに短い名前を付ける（nil なら外す）
- (void)setShortName:(NSString *)name ofHeading:(AWHeading *)heading;

// 最初から折りたたんでおく見出しの経路を足す（日記で、ほかの月を閉じておくため）
- (void)addCollapsedPaths:(NSArray *)paths;

// 本文の位置 location を含む見出しを、一覧で選択状態にする
- (void)selectHeadingAtLocation:(unsigned int)location;

// filePath が path の見出し（日記の日）を、一覧で選択状態にする
- (void)selectItemWithFilePath:(NSString *)path;

// ウインドウを閉じるときに呼ぶ（一覧からこのオブジェクトへの呼び出しを止める）
- (void)detach;

// 紙の色（夜かどうか）が変わったら呼ぶ。一覧の地と文字の色を付け直す
- (void)applyAppearance;

@end
