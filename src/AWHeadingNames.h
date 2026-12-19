// AWHeadingNames.h
// 見出しの「短い名前」（見出し一覧にだけ出す名前）を、本文の見出しに結びつけておくクラス。
// 本文には何も書かない。名前は .cards ファイルに一緒に保存する（AWCardStore）。
//
// 保存する形（1 つの名前ごとの辞書）:
//   headingPath   … 見出しの経路（カードと同じ。例：「第一章/背景」）
//   headingIndex  … 同じ経路が複数あるとき何番目か
//   title         … 本文の見出しの文字
//   name          … 短い名前
//
// 本文を書き換えたときの決まり:
// ・見出しの文字を打ち直しても、見出しが増えたり減ったりしても、同じ見出しに名前がついていく。
// ・見出しを消したときは名前をとっておき、同じ文字の見出しが新しくできたら（取り消し・ほかの場所へ貼り付け）付け直す。

#import <Foundation/Foundation.h>

@interface AWHeadingNames : NSObject
{
    NSMutableArray *unused;   // 今の本文に見出しが無い名前（辞書）
    BOOL fresh;               // ファイルから読んだばかりで、まだ見出しに付けていなければ YES
}

// ファイルから読んだ名前を渡す。次の applyToHeadings:from: で見出しに付ける
- (void)setEntries:(NSArray *)entries;
- (BOOL)isFresh;

// 新しい見出しの配列に、前の見出し（oldHeadings）の名前を引き継ぐ。
// 見出しには経路（path）が付いていること（buildTreeFromHeadings: のあとで呼ぶ）
- (void)applyToHeadings:(NSArray *)newHeadings from:(NSArray *)oldHeadings;

// 保存する形にして返す
- (NSArray *)entriesForHeadings:(NSArray *)headings;

@end
