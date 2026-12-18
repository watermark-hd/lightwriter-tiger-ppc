// AWCommon.h
// アプリ全体で使う小さな道具をまとめたヘッダ

#import <Cocoa/Cocoa.h>

// 64bit の新しい Mac 用（2026-12-17）：Tiger の 10.4 SDK には NSInteger・NSUInteger・CGFloat が無い（10.5 から）。
// 無いときだけ、32bit の意味（int・unsigned int・float）で決めておく。
// こうすると、Mac から呼ばれるメソッドの型を同じ書き方で、Tiger でも 64bit でも正しい大きさにできる
// （64bit では NSInteger は 8 バイト、CGFloat は double になる。int や float のままだと値がでたらめになる）
#ifndef NSINTEGER_DEFINED
typedef int NSInteger;
typedef unsigned int NSUInteger;
#define NSINTEGER_DEFINED 1
#endif
#ifndef CGFLOAT_DEFINED
typedef float CGFloat;
#define CGFLOAT_DEFINED 1
#endif

// 画面に出す文字列を作るためのマクロ。
// gcc-4.0 では @"日本語" の書き方が安全に使えない場合があるため、UTF-8 の C 文字列から NSString を作る。
// Mac の言語が日本語でないときは、English.lproj の Localizable.strings（元は resources/English.strings）で
// 英語に置き換える。表に無い文字列（フォント名・句読点の一覧など）は、そのまま日本語で返る。
static inline NSString *AWLocalized(const char *s)
{
    NSString *key = [NSString stringWithUTF8String:s];
    return [[NSBundle mainBundle] localizedStringForKey:key value:key table:nil];
}
#define AWStr(s) AWLocalized(s)

// 日本語で表示しているか（Mac の言語の設定で決まる。日本語が無ければ英語）
// 字を打つたびに数え直すところでも使うので、1 回調べたら覚えておく（言語はアプリを開き直すまで変わらない）
static inline BOOL AWIsJapanese(void)
{
    static int known = -1;   // -1：まだ調べていない、0：英語、1：日本語
    if (known < 0) {
        NSArray *languages = [[NSBundle mainBundle] preferredLocalizations];
        NSString *first = ([languages count] > 0) ? [languages objectAtIndex:0] : @"Japanese";
        known = ([first isEqualToString:@"Japanese"] || [first hasPrefix:@"ja"]) ? 1 : 0;
    }
    return known == 1;
}

// 時間計測用（秒）。速度テストの NSLog で使う
#define AWNow() ([NSDate timeIntervalSinceReferenceDate])

// 次に起動したときに開くもの（NSUserDefaults の名前）
#define AW_KEY_LAST_MODE      @"AWLastMode"       // "diary"（日記）か "writing"（文章）
#define AW_KEY_LAST_DOCUMENT  @"AWLastDocument"   // 前回の文章のファイルの場所
