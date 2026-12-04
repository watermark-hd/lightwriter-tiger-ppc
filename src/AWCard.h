// AWCard.h
// カード（付箋）1 枚分のデータ。.cards ファイルの 1 項目に対応する。
// カードは原稿全体で常に表示する付箋で、本文のある場所に結びつけておける。
//
// 結びつき（リンク）の記録：
//   headingPath  … 結びつけた場所の見出しの経路（例：「第一章/背景」）。空なら見出しなし
//   headingIndex … 同じ経路の見出しが複数あるとき何番目か
//   anchor       … 結びつけた本文の文章（先頭 20 字まで）。空なら見出しそのものに結びつく
//   offset       … 見出し行の先頭から anchor までの文字数（文章が見つからないときの目安）
//
// 中身は辞書（NSMutableDictionary）で持つ。後の版で項目が増えても、
// 知らない項目を消さずに保存し直せるようにするため。

#import <Foundation/Foundation.h>

@interface AWCard : NSObject
{
    NSMutableDictionary *dict;
}

// 新しいカードを作る（id は自動で作る。結びつきなし）
+ (AWCard *)card;

// ファイルから読んだ辞書でカードを作る
- (id)initWithDictionary:(NSDictionary *)dictionary;
// ファイルに書くための辞書
- (NSDictionary *)dictionaryRepresentation;

- (NSString *)cardID;

- (NSString *)text;
- (void)setText:(NSString *)text;

- (BOOL)isDone;
- (void)setDone:(BOOL)done;

- (int)order;
- (void)setOrder:(int)order;

// カードの色（0 黄・1 青・2 緑・3 ピンク・4 紫・5 灰。Tiger のスティッキーズの色）
- (int)color;
- (void)setColor:(int)color;

// 結びつき
- (BOOL)isLinked;
- (NSString *)headingPath;
- (int)headingIndex;
- (NSString *)anchor;
- (int)offset;
- (void)setLinkWithHeadingPath:(NSString *)path headingIndex:(int)index
                        anchor:(NSString *)anchor offset:(int)offset;
- (void)setOffset:(int)offset;
- (void)removeLink;

// 並び順（order）で比べる。並べ替えに使う
- (NSComparisonResult)compareOrder:(AWCard *)other;

@end
