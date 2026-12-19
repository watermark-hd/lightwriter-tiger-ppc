LightWriter 0.8
================

軽い長文エディタです。報告書・企画書・小説・日記などを、古い Mac でも快適に書けます。
左に見出しの一覧、真ん中にカード（付箋）、右に本文を並べて書けます。

■ 動く環境（お使いの Mac に合わせて、2 つのうちどちらかをお選びください。中身と版の番号は同じです）
  ・LightWriter-0.8-MacOSX10.4-10.12
      Mac OS X 10.4 Tiger 〜 macOS 10.12 Sierra の Mac 向け（PowerPC G4 / G5、Intel）。
      Core 2 Duo などの Intel Mac で 10.6 Snow Leopard・10.7 Lion を使っている方もこちらです。
  ・LightWriter-0.8-macOS10.13+
      macOS 10.13 High Sierra 以降の Mac 向け（Intel、Apple Silicon）。最新の macOS でも動きます。
  ※ 10.4〜10.12 向けの版も 10.13 High Sierra・10.14 Mojave で動きますが、
    「32 ビットのアプリケーション」という注意が出ます。10.13 以降は macOS10.13+ の版をおすすめします。

■ 使い方
  ・LightWriter.app を「アプリケーション」フォルダにドラッグしてください。
  ・ダウンロードしたものを初めて開くとき、開けないと言われたら、
    アプリを control ＋クリック →「開く」を選んでください。
    macOS 15 Sequoia 以降では、一度開こうとしてから「システム設定」→「プライバシーとセキュリティ」を開き、
    下の方の「LightWriter」の「このまま開く」を押してください（最初の 1 回だけです）。
  ・本文はふつうのテキストファイル（.txt、UTF-8）です。ほかのエディタでも開けます。
    Markdown のファイル（.md）も開いて保存できます（「別名で保存」の「フォーマット」で選べます）。
  ・行の頭に「#」「##」「###」をつけた行が見出しになります（「書式」メニューでもつけられます）。
  ・カード（付箋）は「原稿名.txt.cards」という別のファイルに保存されます。
  ・表示は Mac の言語の設定で、日本語か英語に自動で切り替わります。
    英語の表示では、字数の代わりに単語数を数え、ページは 250 語で 1 ページと数えます。
    また英語の表示では、最初のフォントが英字用の Palatino になります。日本語の文章を書くときは、
    環境設定でヒラギノ明朝などの日本語のフォントを選んでください（原稿用紙のマス目も日本語のフォントで合います）。

■ 便利な機能
  ・原稿一覧（左の欄の上の「見出し｜原稿」の「原稿」、⌘⌥3）
    今の原稿と同じフォルダにある原稿（.txt・.md）を並べます。クリックすると、今の原稿を保存してから
    その原稿に切り替わります。右クリックで「名前順」「新しく書いた順」を選べます。
    「新規＋」で、そのフォルダに新しい原稿を作れます。何本かの原稿を並行して書くときに便利です。
  ・原稿をすばやく開く（「ファイル」メニュー、⌘⇧O）
    名前の一部を打つと候補が絞られます。↑↓ で選んで Return で開きます。
  ・フォーカス（「表示」メニュー →「フォーカス」→「今の文」「今の段落」）
    カーソルのある文（段落）だけを濃く、ほかを薄く出します。書いている文に気持ちを集められます。
  ・タイプライター風スクロール（「表示」メニュー）
    キーを打つと、打っている行がいつも画面の真ん中に来ます。
  ・縦書きで書く（「表示」メニュー。Mac OS X 10.7 Lion 以降）
    本文をそのまま縦書きにして書けます。「表示」→「縦書きの 1 行の字数」で、
    1 行を 20 字（原稿用紙）・30 字・40 字（文庫本くらい）にそろえられます。
  ・縦書きで読む（「表示」メニュー、⌘⌃T）
    原稿を文庫本のような縦書きのページにして読めます。
    ← か画面の左半分のクリックで次のページ、→ か右半分で前のページ、Esc で横書きに戻ります。
  ・集中モード（「表示」メニュー、⌘⌃F）
    本文だけを画面いっぱいに出します。Esc で戻ります。
  ・書き出し（「ファイル」メニュー）
    Word（.docx）・RTF・原稿用紙（PDF）に書き出せます。縦書き・ルビにも対応しています。
  ・夜の配色（環境設定の「紙の色」→「夜（紺）」）
    本文・見出し一覧・カード欄がすべて紺の地に生成りの文字になります。暗い部屋でも目が疲れにくい配色です。
  ・一覧の字の大きさ（環境設定の「一覧の字」）
    見出し一覧・原稿一覧・カードの字を 12〜16 ポイントから選べます。
  ・見出しの短い名前
    見出し一覧で見出しをダブルクリックすると、一覧に出す名前を自由に付けられます。
    本文の見出しは変わらず、クリックで飛ぶ場所も同じです。長い見出しを短くしたいときに便利です。
    名前を空にすると、本文の見出しの表示に戻ります。マウスを置くと、本文の見出しの全文が出ます。
    名前は「原稿名.txt.cards」に保存されます。原稿を移すときは一緒に移してください。
    （0.6.1 までの版では、本文の見出しも一緒に変わります。前の版で保存すると、付けた名前は消えます）
    書き出しには、短い名前ではなく本文の見出しが出ます。「見出しも書き出す」を外したときも、
    短い名前を付けた見出しの行は、本文の 1 行として残ります。
  ・見出しやファイル名の全文表示
    長くて「…」で切れている見出し・原稿の名前は、マウスを置くと全文が出ます。
  ・紙の重なり（環境設定。Mac OS X 10.10 Yosemite 以降）
    ウインドウの右端に、重なった紙の絵が出ます。原稿が長くなると厚くなります。
    消したいときは、環境設定の「紙の重なり」のチェックを外してください。
  ・スペルチェック（「編集」→「スペル」）
    英単語のつづりの間違いに赤い下線を引きます。日本語の表示では最初は切ってあり、
    「入力中にスペルチェック」で入れられます。

■ 日記
  ・「ファイル」→「日記を開く」で、日記のフォルダを選ぶと始まります。
  ・1 日 1 ファイル（日記フォルダ/2026-11/2026-11-30.txt）で保存されます。
  ・日記を人に見られたくないときは、「ディスクユーティリティ」で暗号化したディスクイメージを作り、
    その中に日記のフォルダを置いてください。

■ ご注意
  フリーウェアです。現状のまま提供するもので、動作の保証やサポートはありませんが、
  ご意見・ご要望などがあれば Web サイト（https://oldmac.policy-log.jp/）から投稿してください。
  大切な文章は、ときどき別の場所にも保存してください。

----------------------------------------------------------------

LightWriter 0.8
===============

A lightweight long-form text editor for old and new Macs, from PowerPC to Apple Silicon.
Write reports, proposals, novels or a diary with an outline on the left,
sticky-note cards in the middle, and your text on the right.

- Requirements (choose one of the two downloads; same features, same version)
  LightWriter-0.8-MacOSX10.4-10.12: Mac OS X 10.4 Tiger to macOS 10.12 Sierra
    (PowerPC G4/G5, Intel). Also for Core 2 Duo Macs on Snow Leopard or Lion.
  LightWriter-0.8-macOS10.13+: macOS 10.13 High Sierra and later
    (Intel, Apple Silicon), including the latest macOS.
  The 10.4-10.12 version also runs on High Sierra and Mojave with a "32-bit app"
  notice, but on 10.13 or later the macOS10.13+ version is recommended.

- Getting started
  Drag LightWriter.app into your Applications folder.
  If the Mac refuses to open it the first time, Control-click the app and choose "Open".
  On macOS 15 Sequoia or later, try to open it once, then go to System Settings >
  Privacy & Security, scroll down, and click "Open Anyway" next to LightWriter
  (needed only the first time).
  The menus are in English or Japanese, following your Mac's language setting.
  In English, LightWriter counts words (250 words per page) and checks spelling as you type
  (Edit > Spelling). The default font is Palatino; change it in Preferences.
  To write in Japanese, choose a Japanese font such as Hiragino Mincho in Preferences.
  The genkō (manuscript-paper) grid is for Japanese text and lines up only with a Japanese font.

- How it works
  Documents are plain UTF-8 .txt files, so any other editor can open them.
  Markdown (.md) files open and save too (choose the Format when you use Save As).
  Lines starting with #, ## or ### are headings and appear in the outline
  (or use the Format menu). Click a heading to jump to it.
  Cards (sticky notes) stay visible while you write. Select some text and click
  "Add +" to link a card to that place; click the card later to jump back.
  Cards are saved next to the document as "name.txt.cards".
  Your work is backed up every 3 minutes (see Preferences).

- Useful features
  File list (the "Files" tab above the outline, Cmd-Opt-3): the documents in the same
  folder. Click one to save the current document and switch to it. Right-click to sort
  by name or by date modified; "New +" creates a document in that folder.
  Open Quickly (File menu, Cmd-Shift-O): type part of a name, then Return.
  Focus (View menu > Focus > Sentence / Paragraph): only the current sentence or
  paragraph is dark; the rest fades.
  Typewriter Scrolling (View menu): the line you are typing stays in the middle.
  Focus Mode (View menu, Cmd-Ctrl-F): only your text, full screen. Esc to return.
  Word Target (Format menu): set a goal for this document and watch the progress bar.
  Night colors (Preferences > Paper > Night): the text, outline and cards all turn
  navy with cream letters, easy on the eyes in a dark room.
  Export (File menu): Word (.docx), RTF, and Japanese genko paper (PDF).
  Read Vertically (View menu, Cmd-Ctrl-T) and ruby (furigana) are for Japanese text.
  Write Vertically (View menu, Mac OS X 10.7 Lion or later) edits Japanese text in
  vertical lines; set 20, 30 or 40 characters per line in the View menu.
  List text size (Preferences > List Text): 12 to 16 points for the outline,
  file list and cards.
  Short heading names: double-click a heading in the outline to give it your own name.
  Only the outline changes; the text and the place it jumps to stay the same. Clear the
  name to go back to the heading itself. Rest the pointer on it to see the full heading.
  Names are saved in "name.txt.cards"; saving with an older version removes them.
  Exports use the heading from the text. With "Include headings" off, a heading that
  has a short name is kept as an ordinary line of text.
  Long headings and file names: when one is cut off with "...", rest the pointer on it
  to see the full text.
  Page Edges (Preferences, OS X 10.10 Yosemite or later): stacked pages drawn along the
  right edge of the window, thicker as your document grows. Uncheck it to hide them.

- Diary
  File > Open Diary, then choose a folder. One file per day
  (diary folder/2026-11/2026-11-30.txt). To keep it private, put the diary folder
  in an encrypted disk image made with Disk Utility.

Freeware, provided as-is without warranty. There is no support, but comments and
requests are welcome through the website (https://oldmac.policy-log.jp/).
Please keep backups of important writing.
