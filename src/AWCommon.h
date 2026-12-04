// AWCommon.h
// アプリ全体で使う小さな道具をまとめたヘッダ

#import <Cocoa/Cocoa.h>

// 日本語の文字列を作るためのマクロ。
// gcc-4.0 では @"日本語" の書き方が安全に使えない場合があるため、
// UTF-8 の C 文字列から NSString を作る。
#define AWStr(s) [NSString stringWithUTF8String:(s)]

// 時間計測用（秒）。速度テストの NSLog で使う
#define AWNow() ([NSDate timeIntervalSinceReferenceDate])

// 次に起動したときに開くもの（NSUserDefaults の名前）
#define AW_KEY_LAST_MODE      @"AWLastMode"       // "diary"（日記）か "writing"（文章）
#define AW_KEY_LAST_DOCUMENT  @"AWLastDocument"   // 前回の文章のファイルの場所
