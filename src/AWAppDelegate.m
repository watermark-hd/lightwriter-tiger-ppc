// AWAppDelegate.m

#import "AWAppDelegate.h"
#import "AWCommon.h"
#import "AWPrefsController.h"
#import "AWDiary.h"

// メニュー項目を 1 つ追加する小さな関数
static NSMenuItem *AWAddItem(NSMenu *menu, const char *title, SEL action, NSString *key)
{
    return [menu addItemWithTitle:AWStr(title) action:action keyEquivalent:key];
}

// メインメニューに見出し（「ファイル」など）を足し、その中身のメニューを返す
static NSMenu *AWAddSubmenu(NSMenu *mainMenu, NSString *title)
{
    NSMenuItem *item = [mainMenu addItemWithTitle:title action:NULL keyEquivalent:@""];
    NSMenu *submenu = [[[NSMenu alloc] initWithTitle:title] autorelease];
    [mainMenu setSubmenu:submenu forItem:item];
    return submenu;
}

// 「LightWriter について」に出す作者とサイト
#define AW_AUTHOR_NAME  @"watermark_hd"
#define AW_AUTHOR_URL   @"https://oldmac.policy-log.jp/"

@implementation AWAppDelegate

// 「LightWriter について」：標準の画面に、作者・サイト（クリックで開く）・ご意見の送り先の案内を足して出す
- (IBAction)showAboutPanel:(id)sender
{
    NSMutableParagraphStyle *center = [[[NSMutableParagraphStyle alloc] init] autorelease];
    [center setAlignment:NSCenterTextAlignment];
    NSDictionary *plain = [NSDictionary dictionaryWithObjectsAndKeys:
                              [NSFont systemFontOfSize:11.0], NSFontAttributeName,
                              center, NSParagraphStyleAttributeName, nil];
    NSMutableAttributedString *credits = [[[NSMutableAttributedString alloc]
        initWithString:[NSString stringWithFormat:AWStr("作者：%@"), AW_AUTHOR_NAME] attributes:plain] autorelease];
    [credits appendAttributedString:[[[NSAttributedString alloc] initWithString:@"\n" attributes:plain] autorelease]];

    // サイトの URL（青い下線つきのリンク。クリックするとブラウザで開く）
    NSMutableDictionary *link = [[plain mutableCopy] autorelease];
    [link setObject:[NSURL URLWithString:AW_AUTHOR_URL] forKey:NSLinkAttributeName];
    [link setObject:[NSColor blueColor] forKey:NSForegroundColorAttributeName];
    [link setObject:[NSNumber numberWithInt:NSUnderlineStyleSingle] forKey:NSUnderlineStyleAttributeName];
    [credits appendAttributedString:[[[NSAttributedString alloc] initWithString:AW_AUTHOR_URL attributes:link] autorelease]];

    NSString *note = [NSString stringWithFormat:@"\n\n%@", AWStr("サポートはありませんが、ご意見・ご要望などがあれば Web サイトから投稿してください。")];
    [credits appendAttributedString:[[[NSAttributedString alloc] initWithString:note attributes:plain] autorelease]];

    [NSApp orderFrontStandardAboutPanelWithOptions:[NSDictionary dictionaryWithObject:credits forKey:@"Credits"]];
}

- (IBAction)showPreferences:(id)sender
{
    [[AWPrefsController sharedController] showWindow:self];
}

- (IBAction)openDiary:(id)sender
{
    [AWDiary openDiary];
}

- (IBAction)chooseDiaryFolder:(id)sender
{
    if ([AWDiary chooseFolder]) {
        [AWDiary openDiary];
    }
}

// 起動したとき（とウインドウが無いときに Dock をクリックしたとき）、新しい白紙の書類を作るか。
// 前回の続きを開く：前回日記を使っていたら今日の日記を、文章なら前回の文章を開く
- (BOOL)applicationShouldOpenUntitledFile:(NSApplication *)sender
{
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSFileManager *manager = [NSFileManager defaultManager];
    NSString *mode = [ud stringForKey:AW_KEY_LAST_MODE];

    NSString *folder = [AWDiary folder];
    if ([mode isEqualToString:@"diary"] && folder != nil && [manager fileExistsAtPath:folder]) {
        [AWDiary openDiary];
        return NO;
    }
    NSString *last = [ud stringForKey:AW_KEY_LAST_DOCUMENT];
    if (last != nil && [manager fileExistsAtPath:last]) {
        NSError *error = nil;
        NSDocumentController *controller = [NSDocumentController sharedDocumentController];
        if ([controller openDocumentWithContentsOfURL:[NSURL fileURLWithPath:last] display:YES error:&error] != nil) {
            return NO;
        }
    }
    return YES;   // 前回の文章が見つからなければ白紙
}

- (void)buildMainMenu
{
    NSMenu *mainMenu = [[[NSMenu alloc] initWithTitle:@"MainMenu"] autorelease];
    NSMenuItem *item;

    // ---- アプリケーションメニュー（「LightWriter」）----
    NSMenu *appMenu = AWAddSubmenu(mainMenu, @"LightWriter");
    item = AWAddItem(appMenu, "LightWriter について", @selector(showAboutPanel:), @"");
    [item setTarget:self];
    [appMenu addItem:[NSMenuItem separatorItem]];
    item = AWAddItem(appMenu, "環境設定…", @selector(showPreferences:), @",");
    [item setTarget:self];
    [appMenu addItem:[NSMenuItem separatorItem]];
    AWAddItem(appMenu, "LightWriter を隠す", @selector(hide:), @"h");
    item = AWAddItem(appMenu, "ほかを隠す", @selector(hideOtherApplications:), @"h");
    [item setKeyEquivalentModifierMask:(NSCommandKeyMask | NSAlternateKeyMask)];
    AWAddItem(appMenu, "すべてを表示", @selector(unhideAllApplications:), @"");
    [appMenu addItem:[NSMenuItem separatorItem]];
    AWAddItem(appMenu, "LightWriter を終了", @selector(terminate:), @"q");

    // ---- ファイル ----
    NSMenu *fileMenu = AWAddSubmenu(mainMenu, AWStr("ファイル"));
    AWAddItem(fileMenu, "新規", @selector(newDocument:), @"n");
    AWAddItem(fileMenu, "開く…", @selector(openDocument:), @"o");
    // 名前の一部を打って、同じフォルダの原稿・最近の原稿を開く（⌘⇧O。処理は AWWindowController）
    AWAddItem(fileMenu, "原稿をすばやく開く…", @selector(openQuickly:), @"O");
    // 原稿一覧のフォルダに新しい原稿を作る（⌘⌥N）
    item = AWAddItem(fileMenu, "新しい原稿…", @selector(newManuscript:), @"n");
    [item setKeyEquivalentModifierMask:(NSCommandKeyMask | NSAlternateKeyMask)];
    item = AWAddItem(fileMenu, "日記を開く", @selector(openDiary:), @"D");   // 大文字の D で ⌘⇧D
    [item setTarget:self];
    item = AWAddItem(fileMenu, "日記のフォルダを選ぶ…", @selector(chooseDiaryFolder:), @"");
    [item setTarget:self];
    [fileMenu addItem:[NSMenuItem separatorItem]];
    AWAddItem(fileMenu, "閉じる", @selector(performClose:), @"w");
    AWAddItem(fileMenu, "保存", @selector(saveDocument:), @"s");
    AWAddItem(fileMenu, "別名で保存…", @selector(saveDocumentAs:), @"S");
    AWAddItem(fileMenu, "保存した状態に戻す", @selector(revertDocumentToSaved:), @"");
    [fileMenu addItem:[NSMenuItem separatorItem]];
    AWAddItem(fileMenu, "Word 形式で書き出す…", @selector(exportWord:), @"");
    AWAddItem(fileMenu, "RTF 形式で書き出す（Word 2004 など）…", @selector(exportRTF:), @"");
    AWAddItem(fileMenu, "原稿用紙（PDF）で書き出す…", @selector(exportGenkoPDF:), @"");
    item = AWAddItem(fileMenu, "原稿用紙で今の章をプレビュー", @selector(previewGenko:), @"p");
    [item setKeyEquivalentModifierMask:(NSCommandKeyMask | NSAlternateKeyMask)];   // ⌘⌥P

    // ---- 編集 ----
    NSMenu *editMenu = AWAddSubmenu(mainMenu, AWStr("編集"));
    AWAddItem(editMenu, "取り消す", @selector(undo:), @"z");
    AWAddItem(editMenu, "やり直す", @selector(redo:), @"Z");
    [editMenu addItem:[NSMenuItem separatorItem]];
    AWAddItem(editMenu, "カット", @selector(cut:), @"x");
    AWAddItem(editMenu, "コピー", @selector(copy:), @"c");
    AWAddItem(editMenu, "ペースト", @selector(paste:), @"v");
    AWAddItem(editMenu, "削除", @selector(delete:), @"");
    AWAddItem(editMenu, "すべてを選択", @selector(selectAll:), @"a");
    [editMenu addItem:[NSMenuItem separatorItem]];

    // 検索（NSTextView 標準の検索パネルを使う。tag で動作が決まる）
    NSMenu *findMenu = AWAddSubmenu(editMenu, AWStr("検索"));
    item = AWAddItem(findMenu, "検索…", @selector(performFindPanelAction:), @"f");
    [item setTag:1];
    item = AWAddItem(findMenu, "次を検索", @selector(performFindPanelAction:), @"g");
    [item setTag:2];
    item = AWAddItem(findMenu, "前を検索", @selector(performFindPanelAction:), @"G");
    [item setTag:3];
    item = AWAddItem(findMenu, "選択部分を検索に使用", @selector(performFindPanelAction:), @"e");
    [item setTag:7];
    AWAddItem(findMenu, "選択部分へスクロール", @selector(centerSelectionInVisibleArea:), @"j");

    // スペル（NSTextView 標準のスペルチェック。「入力中に〜」だけは設定を覚えるため自前の処理）
    NSMenu *spellMenu = AWAddSubmenu(editMenu, AWStr("スペル"));
    AWAddItem(spellMenu, "スペル…", @selector(showGuessPanel:), @":");
    AWAddItem(spellMenu, "スペルチェック", @selector(checkSpelling:), @";");
    AWAddItem(spellMenu, "入力中にスペルチェック", @selector(toggleSpellChecking:), @"");

    [editMenu addItem:[NSMenuItem separatorItem]];
    item = AWAddItem(editMenu, "特殊文字…", @selector(orderFrontCharacterPalette:), @"t");
    [item setKeyEquivalentModifierMask:(NSCommandKeyMask | NSAlternateKeyMask)];

    // ---- 表示 ----（項目の文字は AWWindowController の validateMenuItem: で「表示／隠す」に変わる）
    NSMenu *viewMenu = AWAddSubmenu(mainMenu, AWStr("表示"));
    item = AWAddItem(viewMenu, "見出し一覧を隠す", @selector(showHeadingList:), @"1");
    [item setKeyEquivalentModifierMask:(NSCommandKeyMask | NSAlternateKeyMask)];
    item = AWAddItem(viewMenu, "原稿一覧を表示", @selector(showFileList:), @"3");
    [item setKeyEquivalentModifierMask:(NSCommandKeyMask | NSAlternateKeyMask)];
    item = AWAddItem(viewMenu, "カード欄を隠す", @selector(toggleCardPane:), @"2");
    [item setKeyEquivalentModifierMask:(NSCommandKeyMask | NSAlternateKeyMask)];
    [viewMenu addItem:[NSMenuItem separatorItem]];
    // フォーカス：今の文・段落だけを濃く、ほかを薄く（tag が AWFocusHighlighter.h の AW_FOCUS_…。処理は AWWindowController）
    NSMenu *focusMenu = AWAddSubmenu(viewMenu, AWStr("フォーカス"));
    item = AWAddItem(focusMenu, "しない", @selector(setFocusMode:), @"");
    [item setTag:0];
    item = AWAddItem(focusMenu, "今の文", @selector(setFocusMode:), @"");
    [item setTag:1];
    item = AWAddItem(focusMenu, "今の段落", @selector(setFocusMode:), @"");
    [item setTag:2];
    // 打っている行をいつも画面の真ん中に置く
    AWAddItem(viewMenu, "タイプライター風スクロール", @selector(toggleTypewriter:), @"");
    [viewMenu addItem:[NSMenuItem separatorItem]];
    // 画面いっぱいに本文だけを出す（⌘⌃F。Esc でも戻る）
    item = AWAddItem(viewMenu, "集中モード", @selector(toggleFocusMode:), @"f");
    [item setKeyEquivalentModifierMask:(NSCommandKeyMask | NSControlKeyMask)];
    // 原稿を文庫本のような縦書きのページにして読む（⌘⌃T。Esc でも戻る）
    // ⌘⌥T は Tiger が「編集 ＞ 特殊文字…」に使うので避ける
    item = AWAddItem(viewMenu, "縦書きで読む", @selector(toggleVerticalReading:), @"t");
    [item setKeyEquivalentModifierMask:(NSCommandKeyMask | NSControlKeyMask)];
    // 本文欄そのものを縦書きにして書く（Mac OS X 10.7 以降だけ。Tiger〜10.6 では灰色）
    AWAddItem(viewMenu, "縦書きで書く", @selector(toggleVerticalLayout:), @"");
    // 縦書きの 1 行の字数（小説の本を意識して書けるように。文庫本はおよそ 1 行 40 字）
    NSMenu *charsMenu = AWAddSubmenu(viewMenu, AWStr("縦書きの 1 行の字数"));
    item = AWAddItem(charsMenu, "20 字（原稿用紙）", @selector(setVerticalChars:), @"");
    [item setTag:20];
    item = AWAddItem(charsMenu, "30 字", @selector(setVerticalChars:), @"");
    [item setTag:30];
    item = AWAddItem(charsMenu, "40 字（文庫本くらい）", @selector(setVerticalChars:), @"");
    [item setTag:40];
    item = AWAddItem(charsMenu, "制限しない", @selector(setVerticalChars:), @"");
    [item setTag:0];

    // ---- 書式 ----（tag が見出しの階層。0 は見出しをやめる。処理は AWWindowController の setHeadingLevel:）
    NSMenu *formatMenu = AWAddSubmenu(mainMenu, AWStr("書式"));
    item = AWAddItem(formatMenu, "大見出しにする", @selector(setHeadingLevel:), @"1");
    [item setTag:1];
    item = AWAddItem(formatMenu, "中見出しにする", @selector(setHeadingLevel:), @"2");
    [item setTag:2];
    item = AWAddItem(formatMenu, "小見出しにする", @selector(setHeadingLevel:), @"3");
    [item setTag:3];
    [formatMenu addItem:[NSMenuItem separatorItem]];
    item = AWAddItem(formatMenu, "見出しをやめる", @selector(setHeadingLevel:), @"0");
    [item setTag:0];
    [formatMenu addItem:[NSMenuItem separatorItem]];
    AWAddItem(formatMenu, "目標字数…", @selector(setGoal:), @"");
    [formatMenu addItem:[NSMenuItem separatorItem]];
    AWAddItem(formatMenu, "今日の日記へ（日記）", @selector(insertToday:), @"d");

    // ---- ウインドウ ----
    NSMenu *windowMenu = AWAddSubmenu(mainMenu, AWStr("ウインドウ"));
    AWAddItem(windowMenu, "しまう", @selector(performMiniaturize:), @"m");
    AWAddItem(windowMenu, "拡大／縮小", @selector(performZoom:), @"");
    [windowMenu addItem:[NSMenuItem separatorItem]];
    AWAddItem(windowMenu, "すべてを手前に移動", @selector(arrangeInFront:), @"");

    [NSApp setMainMenu:mainMenu];
    // Tiger では setAppleMenu: を呼ばないとアプリケーションメニューが正しく出ない。
    // 10.4 SDK のヘッダに宣言がないので performSelector で呼ぶ。
    [NSApp performSelector:@selector(setAppleMenu:) withObject:appMenu];
    [NSApp setWindowsMenu:windowMenu];
}

@end
