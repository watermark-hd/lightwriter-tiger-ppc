// AWVerticalView.h
// 「縦書きで読む」の画面。原稿を文庫本のような縦書きのページにして、1 ページずつめくって読む（書くのは横書きのまま）。
//
//  ┌───────────────────────────┐
//  │   で  あ  吾            第              │  ← 右の行から左へ読む
//  │   あ  る  輩            一              │     字の大きさは環境設定の文字の大きさ
//  │   る  日  は            章              │     行の数・1 行の字数は、画面の大きさで決まる
//  │   。  の  猫                            │
//  │                                          │
//  │                12 / 160                  │  ← ページ番号
//  └───────────────────────────┘
//
// ・字の並べ方（句読点を右上へ、ーやかっこを回す、行頭・行末の決まり、ルビ）は原稿用紙（AWGenkoView）と同じ考え方
// ・マス目は描かない。大見出しの前で改ページする
// ・ページ番号は、下の欄と同じ数え方（A4・40 字 × 30 行）で出す（delegate に聞く）
// ・めくる：← か スペース で次（左へ進む）、→ で前。画面の左半分をクリックで次、右半分で前。Esc で横書きに戻る
// ・描くのは今のページだけ（並べ直しは、開いたときと画面の大きさが変わったときだけ）

#import <Cocoa/Cocoa.h>

@interface AWVerticalView : NSView
{
    NSString *text;              // 原稿（開いたときの写し）
    NSMutableData *cells;        // 並べた字（AWVerticalCell の並び）
    unsigned int cellCount;
    NSMutableData *pageStarts;   // 各ページの最初の字が cells の何番目か（unsigned int の並び）
    unsigned int pageCount;
    NSMutableArray *rubies;      // ルビ（最初の字の番号、字数、ルビの文字）
    NSSize laidOutSize;          // 並べたときの画面の大きさ（変わったら並べ直す）
    int columns, rows;           // 1 ページの行数、1 行の字数
    float cell, pitch;           // 字の大きさ、行と行の間隔（字の大きさ＋すき間）
    unsigned int currentPage;    // 今のページ（0 から）
    unsigned int wantedLocation; // 並べ直したあとに開きたい原稿の位置
    NSFont *font;
    NSFont *headingFont;
    NSTimeInterval lastWheel;    // ホイールでめくりすぎないように、最後にめくった時刻
    id delegate;                 // retain しない
}

// 原稿と、最初に開く位置（原稿の何文字目か）を入れる
- (void)setText:(NSString *)aText location:(unsigned int)location;

// 原稿の location 文字目があるページを開く（見出し一覧のクリックなど）
- (void)showPageForLocation:(unsigned int)location;

// 今のページの最初の字が、原稿の何文字目か（横書きに戻るとき、そこにカーソルを置く）
- (unsigned int)currentLocation;

- (void)setDelegate:(id)aDelegate;

@end

@interface NSObject (AWVerticalViewDelegate)
// Esc が押された（横書きに戻る）
- (IBAction)toggleVerticalReading:(id)sender;
// 下に出すページ番号の文字（今のページの最初の字が原稿の location 文字目）。nil なら画面のページ数を出す
- (NSString *)verticalView:(AWVerticalView *)view pageLabelForLocation:(unsigned int)location;
@end
