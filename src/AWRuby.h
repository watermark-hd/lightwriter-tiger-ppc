// AWRuby.h
// 青空文庫式のルビの書き方を見つけて、「ふつうの文字」と「ルビつきの文字」に分けるクラス（画面は持たない）。
// Word・RTF・原稿用紙 PDF の書き出しで共通に使う。
//
//   漢字《かんじ》        … 《 の直前に続く漢字（々〆〇ヶ も含む）にルビ
//   ｜親文字《おやもじ》  … ｜ から 《 までにルビ（漢字以外にも振れる）
//
// 結果は「段落の切れはし」の配列。1 つの切れはしは辞書で
//   text … 文字（ルビつきなら親文字）
//   ruby … ルビ（ふつうの文字なら無い）

#import <Foundation/Foundation.h>

#define AW_RUBY_TEXT @"text"
#define AW_RUBY_RUBY @"ruby"

@interface AWRuby : NSObject
{
}

// line を切れはしに分ける。enabled が NO なら、分けずにそのまま 1 つの切れはしで返す
+ (NSArray *)segmentsOfString:(NSString *)line enabled:(BOOL)enabled;

@end
