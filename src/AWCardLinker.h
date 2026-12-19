// AWCardLinker.h
// カード（付箋）と本文の結びつきを扱うクラス（画面とは切り離している）。
//
// 結びつけ先を探す決まり：
//   1. 見出し（経路＋何番目か）を探す。見つかればその見出しの範囲で anchor の文章を探す
//   2. 文章が見つかれば、そこへ飛ぶ                                 … AWLinkFound
//   3. anchor が空なら、見出しへ飛ぶ                                 … AWLinkHeading
//   4. 文章が見つからなければ、見出しから offset 文字目のあたりへ飛ぶ … AWLinkMoved
//   5. 見出しも見つからなければ、本文全体で文章を探す。それも無ければ … AWLinkBroken
//   （見出しのない場所に結びつけたカードは、本文全体で文章を探す）

#import <Foundation/Foundation.h>

@class AWCard;

typedef enum {
    AWLinkNone = 0,   // 結びついていない
    AWLinkFound,      // 結びつけた文章が見つかった
    AWLinkHeading,    // 見出しそのものに結びついている
    AWLinkMoved,      // 文章が見つからないので、見出しの中の近い位置を使う
    AWLinkBroken      // 見出しも文章も見つからない（リンク切れ）
} AWLinkStatus;

#define AW_ANCHOR_LENGTH 20   // 結びつけるときに記録する文章の長さ（字）

@interface AWCardLinker : NSObject
{
}

// カードの結びつき先を探す。range には飛ぶ先（文章が見つかればその範囲）が入る
+ (AWLinkStatus)resolveCard:(AWCard *)card
                     inText:(NSString *)text
                   headings:(NSArray *)headings
                      range:(NSRange *)range;

// 本文の選択範囲（長さ 0 ならカーソル位置）にカードを結びつける。
// 選択があればその文章に、なければカーソルのある見出しに結びつく。
// 見出しも選択もなければ NO（結びつけられない）
+ (BOOL)linkCard:(AWCard *)card
       selection:(NSRange)selection
          inText:(NSString *)text
        headings:(NSArray *)headings;

// 経路が path で、同じ経路の index 番目の見出しが、headings の何番目か（無ければ -1）
+ (int)indexOfHeadingWithPath:(NSString *)path index:(int)pathIndex inHeadings:(NSArray *)headings;

@end
