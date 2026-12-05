LightWriter 0.4
================

軽い長文エディタです。報告書・企画書・小説・日記などを、古い Mac でも快適に書けます。
左に見出しの一覧、真ん中にカード（付箋）、右に本文を並べて書けます。

■ 動く環境
  Mac OS X 10.4 Tiger 〜 macOS 10.14 Mojave（PowerPC G4 / G5、Intel）
  ※ macOS 10.13 High Sierra / 10.14 Mojave では、初めて開いたときに
    「32 ビットのアプリケーション」という注意が出ることがあります。そのまま使えます。
  ※ macOS 10.15 Catalina 以降では動きません。

■ 使い方
  ・LightWriter.app を「アプリケーション」フォルダにドラッグしてください。
  ・ダウンロードしたものを初めて開くとき、開けないと言われたら、
    アプリを control ＋クリック →「開く」を選んでください。
  ・本文はふつうのテキストファイル（.txt、UTF-8）です。ほかのエディタでも開けます。
  ・行の頭に「#」「##」「###」をつけた行が見出しになります（「書式」メニューでもつけられます）。
  ・カード（付箋）は「原稿名.txt.cards」という別のファイルに保存されます。
  ・表示は Mac の言語の設定で、日本語か英語に自動で切り替わります。
    英語の表示では、字数の代わりに単語数を数え、ページは 250 語で 1 ページと数えます。
    また英語の表示では、最初のフォントが英字用の Palatino になります。日本語の文章を書くときは、
    環境設定でヒラギノ明朝などの日本語のフォントを選んでください（原稿用紙のマス目も日本語のフォントで合います）。

■ 便利な機能
  ・縦書きで読む（「表示」メニュー、⌘⌃T）
    原稿を文庫本のような縦書きのページにして読めます。
    ← か画面の左半分のクリックで次のページ、→ か右半分で前のページ、Esc で横書きに戻ります。
  ・集中モード（「表示」メニュー、⌘⌃F）
    本文だけを画面いっぱいに出します。Esc で戻ります。
  ・書き出し（「ファイル」メニュー）
    Word（.docx）・RTF・原稿用紙（PDF）に書き出せます。縦書き・ルビにも対応しています。
  ・夜の配色（環境設定の「紙の色」→「夜（紺）」）
    本文・見出し一覧・カード欄がすべて紺の地に生成りの文字になります。暗い部屋でも目が疲れにくい配色です。
  ・スペルチェック（「編集」→「スペル」）
    英単語のつづりの間違いに赤い下線を引きます。日本語の表示では最初は切ってあり、
    「入力中にスペルチェック」で入れられます。

■ 日記
  ・「ファイル」→「日記を開く」で、日記のフォルダを選ぶと始まります。
  ・1 日 1 ファイル（日記フォルダ/2026-11/2026-11-30.txt）で保存されます。
  ・日記を人に見られたくないときは、「ディスクユーティリティ」で暗号化したディスクイメージを作り、
    その中に日記のフォルダを置いてください。

■ ご注意
  フリーウェアです。現状のまま提供し、サポートはいたしません。
  大切な文章は、ときどき別の場所にも保存してください。

----------------------------------------------------------------

LightWriter 0.4
===============

A lightweight long-form text editor for old and new Macs.
Write reports, proposals, novels or a diary with an outline on the left,
sticky-note cards in the middle, and your text on the right.

- Requirements
  Mac OS X 10.4 Tiger to macOS 10.14 Mojave (PowerPC G4/G5, Intel).
  High Sierra / Mojave may show a "32-bit app" notice once; it still works.
  It does not run on macOS 10.15 Catalina or later.

- Getting started
  Drag LightWriter.app into your Applications folder.
  If the Mac refuses to open it the first time, Control-click the app and choose "Open".
  The menus are in English or Japanese, following your Mac's language setting.
  In English, LightWriter counts words (250 words per page) and checks spelling as you type
  (Edit > Spelling). The default font is Palatino; change it in Preferences.
  To write in Japanese, choose a Japanese font such as Hiragino Mincho in Preferences.
  The genkō (manuscript-paper) grid is for Japanese text and lines up only with a Japanese font.

- How it works
  Documents are plain UTF-8 .txt files, so any other editor can open them.
  Lines starting with #, ## or ### are headings and appear in the outline
  (or use the Format menu). Click a heading to jump to it.
  Cards (sticky notes) stay visible while you write. Select some text and click
  "Add +" to link a card to that place; click the card later to jump back.
  Cards are saved next to the document as "name.txt.cards".
  Your work is backed up every 3 minutes (see Preferences).

- Useful features
  Focus Mode (View menu, Cmd-Ctrl-F): only your text, full screen. Esc to return.
  Word Target (Format menu): set a goal for this document and watch the progress bar.
  Night colors (Preferences > Paper > Night): the text, outline and cards all turn
  navy with cream letters, easy on the eyes in a dark room.
  Export (File menu): Word (.docx), RTF, and Japanese genko paper (PDF).
  Read Vertically (View menu, Cmd-Ctrl-T) and ruby (furigana) are for Japanese text.

- Diary
  File > Open Diary, then choose a folder. One file per day
  (diary folder/2026-11/2026-11-30.txt). To keep it private, put the diary folder
  in an encrypted disk image made with Disk Utility.

Freeware. Provided as-is, with no support. Please keep backups of important writing.
