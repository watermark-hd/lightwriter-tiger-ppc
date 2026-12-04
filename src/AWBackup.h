// AWBackup.h
// 自動バックアップ（3 分ごと・日付つきのコピーを 5 世代）を受け持つクラス。
//
// ・保存先は「書類/LightWriter バックアップ」（環境設定で変えられる）
// ・環境設定で「もう 1 か所」（USB メモリなど）を選ぶと、そこにも同じように残す
// ・原稿：  バックアップ/原稿.txt（書類）/原稿 2026-11-30_211500.txt  （カードがあれば .cards も）
// ・日記：  バックアップ/日記（日記フォルダ名）/2026/日記フォルダ名 2026-11-30_211500/2026-11/…
//          （書いている年の分だけを丸ごと。年ごとに 5 世代。過去の年のバックアップはそのまま残る）
// ・それぞれ新しい 5 つだけを残し、古いものから消す（このクラスが作ったものだけを消す）

#import <Cocoa/Cocoa.h>

#define AW_KEY_BACKUP_FOLDER        @"AWBackupFolder"        // バックアップの保存先
#define AW_KEY_BACKUP_EXTRA_FOLDER  @"AWBackupExtraFolder"   // もう 1 か所（無ければ空）
#define AW_BACKUP_GENERATIONS       5

@interface AWBackup : NSObject
{
}

// 保存先（設定が無ければ「書類/LightWriter バックアップ」）
+ (NSString *)folder;
// もう 1 か所（選んでいなければ nil）
+ (NSString *)extraFolder;

// 原稿 path の今の本文 text を、日付つきでコピーする。cardsPath のファイルがあれば一緒にコピーする
+ (void)backupDocumentAtPath:(NSString *)path text:(NSString *)text cardsPath:(NSString *)cardsPath;

// 日記フォルダの、dayPath の年の分を丸ごとコピーする。dayPath（今書いている日）は保存前の本文 text で書き込む
+ (void)backupDiaryFolder:(NSString *)diaryFolder dayPath:(NSString *)dayPath text:(NSString *)text;

@end
