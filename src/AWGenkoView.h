// AWGenkoView.h
// 本文を「400 字詰め原稿用紙（20 行 × 20 字）」に縦書きで並べて描く画面の部品。PDF の書き出しに使う。
//
//  ┌──────────────┬─┬──────────────┐  A4 横置き
//  │ 10 行          │版│ 10 行（右から書く）│  1 行 = 20 マス（上から下）
//  └──────────────┴心┴──────────────┘
//
// ・1 マスに 1 文字。半角の英数字は全角にする
// ・「、。」は右上に寄せる。小さい「ゃ」「っ」などは少し右上に
// ・「ー」「（）」「「」」「……」などは 90 度回して、縦書きの形にする
// ・行の頭に「、。」」』）」が来るときは、前の行の下にぶら下げる（原稿用紙の決まり）
// ・行の終わりに「「（」が来るときは、次の行に送る
// ・空の行は 1 行あける。見出しは 3〜5 マス下げる
// ・ルビ（漢字《かんじ》）は、親文字の右の、行と行のすき間に小さく振る
//
// PDF にするときは exportText:… を使う（印刷の仕組み NSPrintOperation で、1 枚ずつ描く）

#import <Cocoa/Cocoa.h>

@interface AWGenkoView : NSView
{
    NSMutableData *cells;     // 並べた文字（AWGenkoCell の配列）
    unsigned int cellCount;
    NSMutableArray *pageStarts; // 各ページの最初の文字が cells の何番目か（NSNumber）
    unsigned int pageCount;
    NSString *title;          // 版心（真ん中の欄）に小さく書く題名
    NSFont *font;             // 本文の字
    NSFont *headingFont;      // 見出しの字
    NSMutableArray *rubies;   // ルビ（first：親文字の最初のマス、count：親文字のマス数、ruby：ルビの文字）
}

// text を原稿用紙に並べた部品を作る
- (id)initWithText:(NSString *)text
             title:(NSString *)aTitle
   includeHeadings:(BOOL)includeHeadings
      keepHeadings:(NSIndexSet *)keepHeadings
      chapterBreak:(BOOL)chapterBreak
              ruby:(BOOL)ruby;

- (unsigned int)pageCount;

// text を原稿用紙の PDF にして path に書き出す。ページ数を pages に入れる（NULL でもよい）
+ (BOOL)exportText:(NSString *)text
             title:(NSString *)aTitle
            toPath:(NSString *)path
   includeHeadings:(BOOL)includeHeadings
      keepHeadings:(NSIndexSet *)keepHeadings
      chapterBreak:(BOOL)chapterBreak
              ruby:(BOOL)ruby
             pages:(unsigned int *)pages
             error:(NSString **)message;

@end
