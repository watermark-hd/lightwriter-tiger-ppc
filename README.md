# LightWriter

A lightweight long-form text editor for old and new Macs: PowerPC on Mac OS X 10.4 Tiger up to Apple Silicon.
PowerPC の古い Mac から Apple Silicon の Mac まで快適に動く、長文（報告書・企画書・小説・日記）向けのテキストエディタです。

![icon](resources/icon_1024.png)

**Download:** get it from the project page at [oldmac.policy-log.jp/en/apps/lightwriter](https://oldmac.policy-log.jp/en/apps/lightwriter/),
or grab a zip from [Releases](https://github.com/watermark-hd/lightwriter-tiger-ppc/releases/latest)
(not the green "Code" button above, which only has the source).

**ダウンロード:** 説明ページ [oldmac.policy-log.jp/ja/apps/lightwriter](https://oldmac.policy-log.jp/ja/apps/lightwriter/) から、
または [Releases](https://github.com/watermark-hd/lightwriter-tiger-ppc/releases/latest) の zip をどうぞ
(上の緑の「Code」ボタンはソースコードのみで、アプリは入っていません)。

## Features / 主な機能

- Plain UTF-8 `.txt` (and `.md`) documents. Lines starting with `#`, `##`, `###` are headings.
  本文はふつうのテキストファイル（.txt・.md）。`#` で始まる行が見出しになり、左の一覧から飛べます。
- Short heading names: double-click a heading in the outline to rename it there only; the text does not change.
  見出しの短い名前：一覧でダブルクリックすると、本文はそのままで、一覧に出す名前だけを変えられます。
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
- Write Vertically (Mac OS X 10.7 or later), with 20/30/40 characters per line. 縦書きで書く（10.7 以降。1 行の字数を選べます）。
- English and Japanese menus, chosen automatically from the Mac's language setting.
  In English: word count, 250 words per page, Palatino, and spell checking as you type.
  表示は Mac の言語の設定で日本語／英語に自動で切り替わります（英語では単語数・スペルチェック）。

## Requirements / 動作環境

Two downloads with the same features and version number / 中身と版の番号が同じ 2 つの版があります:

- `LightWriter-<version>-MacOSX10.4-10.12.zip`: Mac OS X 10.4 Tiger – macOS 10.12 Sierra (PowerPC G4/G5, Intel; ppc + i386).
  Also for Core 2 Duo Macs on Snow Leopard or Lion. 10.4〜10.12 の Mac 向け（10.6・10.7 の Core 2 Duo の Mac も）。
- `LightWriter-<version>-macOS10.13+.zip`: macOS 10.13 High Sierra and later (x86_64 + arm64, Intel and Apple Silicon).
  10.13 High Sierra 以降の Mac 向け（Intel・Apple Silicon）。

## Building / ビルド

The Tiger version is built on Tiger with Xcode 2.5 (`/usr/bin/gcc-4.0`, `MacOSX10.4u.sdk`);
the macOS 10.13+ version is built from the same source with the Command Line Tools' clang (`make modern`).
No Xcode project or nib files; the whole UI is built in code.

```sh
make        # build/LightWriter.app
make run    # build and launch
make zip           # build/LightWriter-0.8-MacOSX10.4-10.12.zip (on Tiger)
make modern-zip    # build/LightWriter-0.8-macOS10.13+.zip (on a recent Mac)
```

See [docs/ReadMe.txt](docs/ReadMe.txt) for the user guide (Japanese / English).

## License / ご注意

Freeware, provided as-is without warranty. There is no support, but comments and requests are welcome
through the website ([oldmac.policy-log.jp](https://oldmac.policy-log.jp/)).
フリーウェアです。現状のまま提供するもので、動作の保証やサポートはありませんが、
ご意見・ご要望などがあれば Web サイトから投稿してください。
