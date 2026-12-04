// AWDiary.h
// 日記モードの決まりごとをまとめたクラス。
//
// ・日記は 1 日 1 ファイル。月ごとのフォルダに入れる。
//     日記フォルダ/2026-11/2026-11-30.txt
// ・ファイルの 1 行目は「# 2026年11月30日（月） 晴れ」。その下が本文
// ・日記フォルダは設定（NSUserDefaults の AWDiaryFolder）に覚えておく
// ・日記フォルダの中の日のファイルを開くと、ウインドウが日記モードになる

#import <Cocoa/Cocoa.h>

@interface AWDiary : NSObject
{
}

// 日記フォルダ（まだ決めていなければ nil）
+ (NSString *)folder;

// フォルダを選ぶ画面を出して決める。選んだら YES
+ (BOOL)chooseFolder;

// path が日記のファイル（日記フォルダ/年-月/年-月-日.txt）なら YES
+ (BOOL)isDiaryFile:(NSString *)path;

// 日記のファイルの題名（例：「2026年11月30日（月）」）
+ (NSString *)titleOfFile:(NSString *)path;

// 日記のファイルの月の題名（例：「2026年11月」）
+ (NSString *)monthTitleOfFile:(NSString *)path;

// 日記のファイルの年（「2026年」）と、年を除いた月（「11月」）。見出し一覧の題名
+ (NSString *)yearTitleOfFile:(NSString *)path;
+ (NSString *)shortMonthTitleOfFile:(NSString *)path;

// 見出し一覧に出す日記の目次。年（第 1 階層）・月（第 2 階層）・日（第 3 階層）の AWHeading を古い順に返す。
// 日の見出しの filePath はその日のファイル、年と月の見出しの filePath は空の文字列
+ (NSArray *)diaryHeadings;

// 今日の日記を開く。今日のページがまだなければ、天気を聞いてから作る。
// 日記のウインドウがもう開いていれば、そのウインドウで今日のページに切り替える
+ (void)openDiary;

// 上と同じ。frame が nil でなければ、新しく開くウインドウをその場所・大きさにする（NSValue の NSRect）。
// 開いた（前に出した）書類を返す。やめたときは nil
+ (NSDocument *)openDiaryWithFrame:(NSValue *)frame;

@end
