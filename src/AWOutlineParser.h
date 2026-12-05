// AWOutlineParser.h
// 本文から見出しを探すクラス。
// 書き出しやコルクボードでも使うので、画面とは切り離した独立クラスにしている。
//
// 見出しの決まり（CLAUDE.md 4 章）:
//   「#」または「■」で始まる行 … 第 1 階層
//   「##」または「□」で始まる行 … 第 2 階層
//   「###」で始まる行         … 第 3 階層
//   記号の後のスペース（半角・全角・タブ）はあってもなくてもよい。
//   「####」のように 4 個以上の # は見出しとしない。

#import <Foundation/Foundation.h>

@class AWHeading;

@interface AWOutlineParser : NSObject
{
}

// 1 行が見出しなら階層（1〜3）を、見出しでなければ 0 を返す。
// titleStart には見出しの文字が始まる位置（記号と空白の後）が入る（NULL でもよい）
+ (int)headingLevelInString:(NSString *)text
                  lineStart:(unsigned int)lineStart
                contentsEnd:(unsigned int)contentsEnd
                 titleStart:(unsigned int *)titleStart;

// 本文全体を調べて、AWHeading の配列を返す（本文の先頭から順）
+ (NSArray *)headingsInString:(NSString *)text;

// 上の配列に親子関係と経路（path）、同じ経路の何番目か（pathIndex）をつけ、いちばん上の階層の見出しだけを返す。
// 例えば第 1 階層の下にいきなり第 3 階層があれば、第 1 階層の子にする。
+ (NSArray *)buildTreeFromHeadings:(NSArray *)headings;

// 位置 location を含む見出しの番号（headings の何番目か）を返す。
// 最初の見出しより前なら -1。
+ (int)indexOfHeadingAtLocation:(unsigned int)location inHeadings:(NSArray *)headings;

// 範囲内の文字数を数える（改行は数えない。絵文字などの 2 つで 1 文字の組は 1 文字）
+ (unsigned int)characterCountOfString:(NSString *)text range:(NSRange)range;

// 範囲内の単語の数を数える（英語の表示のとき使う）。
// 空白で区切られたまとまりを 1 語とする（英字か数字を含むものだけ。「—」だけのまとまりは数えない）。
// 日本語の字（かな・漢字など）は、Word と同じく 1 字を 1 語と数える。
+ (unsigned int)wordCountOfString:(NSString *)text range:(NSRange)range;

// 表示の言語に合わせて数える（日本語なら字数、英語なら単語数）
+ (unsigned int)countOfString:(NSString *)text range:(NSRange)range;

@end
