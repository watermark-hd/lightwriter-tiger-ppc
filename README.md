# LightWriter

A lightweight long-form text editor for PowerPC Macs (Mac OS X 10.4 Tiger and later).
PowerPC の古い Mac でも快適に動く、長文（報告書・企画書・小説・日記）向けのテキストエディタです。

![icon](resources/icon_1024.png)

**Download:** get it from the project page at [oldmac.policy-log.jp/en/apps/lightwriter](https://oldmac.policy-log.jp/en/apps/lightwriter/),
or grab `LightWriter-<version>.zip` from [Releases](https://github.com/watermark-hd/lightwriter-tiger-ppc/releases/latest)
(not the green "Code" button above, which only has the source).

**ダウンロード:** 説明ページ [oldmac.policy-log.jp/ja/apps/lightwriter](https://oldmac.policy-log.jp/ja/apps/lightwriter/) から、
または [Releases](https://github.com/watermark-hd/lightwriter-tiger-ppc/releases/latest) の `LightWriter-版.zip` をどうぞ
(上の緑の「Code」ボタンはソースコードのみで、アプリは入っていません)。

## Features / 主な機能

- Plain UTF-8 `.txt` (and `.md`) documents. Lines starting with `#`, `##`, `###` are headings.
  本文はふつうのテキストファイル（.txt・.md）。`#` で始まる行が見出しになり、左の一覧から飛べます。
- File list: the other documents in the same folder, one click to switch; Open Quickly (Cmd-Shift-O).
  原稿一覧（同じフォルダの原稿をクリックで切り替え）と、名前を打って開く「原稿をすばやく開く」（⌘⇧O）。
- Focus on the current sentence or paragraph, and typewriter scrolling.
  今の文・段落だけを濃くする「フォーカス」と、タイプライター風スクロール。
- Sticky-note cards linked to places in the text (saved as `name.txt.cards`).
  原稿全体で使う付箋（カード）。本文の場所に結びつけて、クリックで飛べます。
- Diary mode (one file per day), focus mode (full screen, clock and battery), night colors,
  faint manuscript-paper grid. 日記モード、集中モード、夜の配色、原稿用紙のマス目。
- Export: Word (.docx, vertical writing), RTF (for Word 2004), 400-character manuscript-paper PDF,
  with Aozora-style ruby (`漢字《かんじ》`). 縦書きの Word・RTF・原稿用紙 PDF に書き出し（ルビ対応）。
- Automatic backups (every 3 minutes, 5 generations). 3 分ごとの自動バックアップ。
- Read Vertically: the whole manuscript as paperback-style vertical pages. 縦書きで読む（文庫本風）。
- English and Japanese menus, chosen automatically from the Mac's language setting.
  In English: word count, 250 words per page, Palatino, and spell checking as you type.
  表示は Mac の言語の設定で日本語／英語に自動で切り替わります（英語では単語数・スペルチェック）。

## Requirements / 動作環境

Mac OS X 10.4 Tiger – macOS 10.14 Mojave (PowerPC G4/G5, Intel). Universal Binary (ppc + i386).
Does not run on Catalina or later.

## Building / ビルド

Built on Tiger with Xcode 2.5 (`/usr/bin/gcc-4.0`, `MacOSX10.4u.sdk`). No Xcode project or nib files;
the whole UI is built in code.

```sh
make        # build/LightWriter.app
make run    # build and launch
make dist   # build/LightWriter-0.5.1.dmg
```

See [docs/ReadMe.txt](docs/ReadMe.txt) for the user guide (Japanese / English).

## License / ご注意

Freeware, provided as-is without warranty. There is no support, but comments and requests are welcome
through the website ([oldmac.policy-log.jp](https://oldmac.policy-log.jp/)).
フリーウェアです。現状のまま提供するもので、動作の保証やサポートはありませんが、
ご意見・ご要望などがあれば Web サイトから投稿してください。
