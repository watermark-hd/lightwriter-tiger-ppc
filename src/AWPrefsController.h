// AWPrefsController.h
// 環境設定ウインドウ（フォント・文字の大きさ・行間）。アプリに 1 つだけ作る。
//
//  ┌ 環境設定 ───────────────────────────┐
//  │  フォント： ヒラギノ明朝 Pro W3  14 pt  [変更…] │
//  │      行間： [ 8 pt ▼]   字間： [ 0 pt ▼]       │
//  │    紙の色： [生成り ▼]   余白： [ふつう ▼]     │
//  │      罫線： [なし ▼]  本文の後ろに薄くマス目を敷く │
//  │ バックアップ（3 分ごと・5 世代）                │
//  │    保存先： ~/書類/LightWriter バックアップ [変更…]│
//  │ もう1か所： （なし）            [選ぶ…] [やめる] │
//  │ [標準に戻す]                              │
//  └──────────────────────────────────┘

#import <Cocoa/Cocoa.h>

@interface AWPrefsController : NSWindowController
{
    NSTextField *fontLabel;       // 今のフォント名と大きさ
    NSPopUpButton *spacingPopup;  // 行間を選ぶ
    NSPopUpButton *letterSpacingPopup;  // 字間を選ぶ
    NSPopUpButton *paperPopup;    // 紙の色（白・生成り・薄緑）
    NSPopUpButton *marginPopup;   // 本文の余白（狭い・ふつう・広い）
    NSPopUpButton *gridPopup;     // 罫線（なし・原稿用紙の薄茶・薄緑）
    NSPopUpButton *paneFontPopup; // 一覧の文字の大きさ（標準・大きめ・もっと大きく・特大）
    NSButton *pageEdgesCheck;     // 右端に重なった紙を描く（10.10 以降だけ。古い OS では nil）
    NSTextField *backupLabel;     // バックアップの保存先
    NSTextField *extraLabel;      // もう 1 か所の保存先
}

+ (AWPrefsController *)sharedController;

- (IBAction)chooseFont:(id)sender;
- (IBAction)spacingChanged:(id)sender;
- (IBAction)letterSpacingChanged:(id)sender;
- (IBAction)resetToDefaults:(id)sender;
- (IBAction)appearanceChanged:(id)sender;
- (IBAction)chooseBackupFolder:(id)sender;
- (IBAction)chooseExtraFolder:(id)sender;
- (IBAction)clearExtraFolder:(id)sender;

@end
