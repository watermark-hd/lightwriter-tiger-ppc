// AWCardStore.h
// 1 つの原稿のカードをすべて持ち、.cards ファイル（XML の property list）に読み書きするクラス。

#import <Foundation/Foundation.h>

@class AWCard;

@interface AWCardStore : NSObject
{
    NSMutableArray *cards;
    BOOL loadFailed;   // ファイルが読めなかったら YES（そのときは上書き保存しない）
    int targetType;    // 目標字数の種類（0 なし、1 以上＝これだけは書く、2 以内＝これを超えない）
    int targetCount;   // 目標字数
    NSArray *headingNames;   // 見出しの短い名前（辞書の配列。形は AWHeadingNames.h）
}

// ファイルから読む。ファイルが無いときはカード 0 枚で YES。
// 壊れている・新しすぎる形式のときは NO を返し、以後の保存を止める（中身を消さないため）。
- (BOOL)loadFromFile:(NSString *)path;
- (BOOL)writeToFile:(NSString *)path;
- (BOOL)loadFailed;

- (unsigned int)count;
// チェックが入っていないカードの数（書き漏らし確認用）
- (unsigned int)uncheckedCount;

// すべてのカード（並び順どおり）
- (NSArray *)sortedCards;
// 次に足すカードの並び順の番号（いちばん下に足す）
- (int)nextOrder;

- (void)addCard:(AWCard *)card;

// この原稿の目標字数（.cards ファイルに一緒に保存する。種類 0 は目標なし）
- (int)targetType;
- (int)targetCount;
- (void)setTargetType:(int)type count:(int)count;
// 見出しの短い名前（.cards ファイルに一緒に保存する）
- (NSArray *)headingNames;
- (void)setHeadingNames:(NSArray *)names;
- (void)removeCard:(AWCard *)card;

@end
