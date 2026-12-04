// AWAppDelegate.h
// アプリ全体の世話係。メインメニューをコードで作る。

#import <Cocoa/Cocoa.h>

@interface AWAppDelegate : NSObject
{
}

- (void)buildMainMenu;
- (IBAction)showPreferences:(id)sender;
- (IBAction)openDiary:(id)sender;          // 今月の日記を開く
- (IBAction)chooseDiaryFolder:(id)sender;  // 日記のフォルダを選び直す

@end
