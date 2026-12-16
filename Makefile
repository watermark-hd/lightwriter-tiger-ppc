# LightWriter の Makefile（iBook G4 / Mac OS X 10.4 Tiger の Xcode 2.5 用）
#
#   make            … ビルド（build/LightWriter.app ができる）
#   make run        … ビルドして起動
#   make testdata   … 速度テスト用の 10 万字ファイルを build/testdata.txt に作る
#   make runtest    … テスト用ファイルを開いた状態で起動
#   make clean      … ビルドしたものを消す
#   make dist       … 配布用 dmg を作る（未作成）

APP     = LightWriter
CC      = /usr/bin/gcc-4.0
SDK     = /Developer/SDKs/MacOSX10.4u.sdk
ARCHS   = -arch ppc -arch i386
# -Wstrict-selector-match：型のわからない相手（id）に、同じ名前で戻り値の型が違う命令を
#   送ったときに警告する。見出しの location が NSTextTab の location（float）と
#   取り違えられて位置が壊れた不具合（2026-11-30）の再発防止。
CFLAGS  = $(ARCHS) -isysroot $(SDK) -mmacosx-version-min=10.4 -O2 -Wall -Wstrict-selector-match
LDFLAGS = $(ARCHS) -isysroot $(SDK) -mmacosx-version-min=10.4 -framework Cocoa -framework Carbon -framework IOKit

SRCS    = $(wildcard src/*.m)
HEADERS = $(wildcard src/*.h)
OBJS    = $(patsubst src/%.m,build/obj/%.o,$(SRCS))

APPDIR    = build/$(APP).app
EXE       = $(APPDIR)/Contents/MacOS/$(APP)
PLIST     = $(APPDIR)/Contents/Info.plist
PKGINFO   = $(APPDIR)/Contents/PkgInfo
LPROJ     = $(APPDIR)/Contents/Resources/Japanese.lproj/Localizable.strings
ENSTRINGS = $(APPDIR)/Contents/Resources/English.lproj/Localizable.strings
ICON      = $(APPDIR)/Contents/Resources/LightWriter.icns
JAINFO    = $(APPDIR)/Contents/Resources/Japanese.lproj/InfoPlist.strings
ENINFO    = $(APPDIR)/Contents/Resources/English.lproj/InfoPlist.strings
VERSION   = 0.5.1
DMG       = build/LightWriter-$(VERSION).dmg
ZIP       = build/LightWriter-$(VERSION).zip
TESTDATA  = build/testdata.txt

.PHONY: all run runtest testdata clean dist zip exporttest genkotest

all: $(EXE) $(PLIST) $(PKGINFO) $(LPROJ) $(ENSTRINGS) $(JAINFO) $(ENINFO) $(ICON)

# 実行ファイル（PPC 版と Intel 版をまとめた Universal Binary）
$(EXE): $(OBJS)
	@mkdir -p $(dir $@)
	$(CC) $(LDFLAGS) -o $@ $(OBJS)
	touch $(APPDIR)   # Finder でアプリの日付が新しくなるように（中身だけ変わっても日付が古いままになるため）

# ヘッダが変わったら全部作り直す（-MMD は複数 -arch と一緒に使えないため）
build/obj/%.o: src/%.m $(HEADERS)
	@mkdir -p build/obj
	$(CC) $(CFLAGS) -c $< -o $@

$(PLIST): Info.plist
	@mkdir -p $(dir $@)
	cp Info.plist $@

$(PKGINFO):
	@mkdir -p $(dir $@)
	printf 'APPL????' > $@

# 日本語の .lproj があると、保存ダイアログなど Cocoa 標準の表示が日本語になる。
# 空のフォルダだと日本語版と認められないので、中身の無い表を入れる（日本語はプログラムの文字列そのまま）
$(LPROJ):
	@mkdir -p $(dir $@)
	printf '/* 日本語はプログラムの文字列をそのまま使う */\n' | iconv -f UTF-8 -t UTF-16 > $@

# 英語の表示（Mac の言語が日本語でないとき）。Tiger でも確実に読めるよう UTF-16 に変えて入れる
$(ENSTRINGS): resources/English.strings
	@mkdir -p $(dir $@)
	iconv -f UTF-8 -t UTF-16 resources/English.strings > $@

# 保存の画面の「ファイル形式」（テキスト／Markdown）の名前。これも UTF-16 に変えて入れる
$(JAINFO): resources/Japanese-InfoPlist.strings
	@mkdir -p $(dir $@)
	iconv -f UTF-8 -t UTF-16 resources/Japanese-InfoPlist.strings > $@

$(ENINFO): resources/English-InfoPlist.strings
	@mkdir -p $(dir $@)
	iconv -f UTF-8 -t UTF-16 resources/English-InfoPlist.strings > $@

# アイコン（手元の新しい Mac で tools/make_icon.py --final → tools/make_icns.py を実行して作ったもの）
$(ICON): resources/LightWriter.icns
	@mkdir -p $(dir $@)
	cp resources/LightWriter.icns $@

run: all
	open $(APPDIR)

testdata: $(TESTDATA)

$(TESTDATA): tools/make_testdata.pl
	@mkdir -p build
	perl tools/make_testdata.pl > $@

runtest: all $(TESTDATA)
	open -a $(CURDIR)/$(APPDIR) $(TESTDATA)

# Word 書き出しを画面なしで試す（build/testdata.txt から build/test0〜2.docx を作る）
exporttest: $(TESTDATA)
	$(CC) $(CFLAGS) -Isrc -framework Foundation -o build/export_test tools/export_test.m \
		src/AWDocxExporter.m src/AWRtfExporter.m src/AWRuby.m src/AWOutlineParser.m src/AWHeading.m
	build/export_test $(TESTDATA) $(CURDIR)/build

# 原稿用紙 PDF を画面なしで試す（build/testdata.txt から build/genko.pdf を作る）
genkotest: $(TESTDATA)
	$(CC) $(CFLAGS) -Isrc -framework Cocoa -o build/genko_test tools/genko_test.m \
		src/AWGenkoView.m src/AWDocxExporter.m src/AWRuby.m src/AWOutlineParser.m src/AWHeading.m
	build/genko_test $(TESTDATA) $(CURDIR)/build/genko.pdf

clean:
	rm -rf build

# 配布用のディスクイメージ（dmg）。アプリと「はじめにお読みください」を入れる
dist: all
	rm -rf build/dist $(DMG)
	mkdir -p build/dist
	cp -R $(APPDIR) build/dist/
	# ReadMe.txt の頭に UTF-8 の印（BOM）を付ける。付けないと Tiger のテキストエディットで文字化けする
	(printf '\357\273\277'; cat docs/ReadMe.txt) > build/dist/ReadMe.txt
	# ビルドの直後は hdiutil が失敗することがあるので、だめなら 3 秒待ってもう 1 回
	hdiutil create -volname "LightWriter $(VERSION)" -srcfolder build/dist -format UDZO -ov $(DMG) \
		|| (sleep 3; hdiutil create -volname "LightWriter $(VERSION)" -srcfolder build/dist -format UDZO -ov $(DMG))
	@echo "できました：$(DMG)"

# 自分のサイトで配る zip（中身は「LightWriter-版番号」フォルダ：アプリと ReadMe.txt）。
# ditto で固めると、アプリの中の情報（実行できる印など）を失わずに zip にできる
zip: all
	rm -rf build/zip $(ZIP)
	mkdir -p build/zip/LightWriter-$(VERSION)
	cp -R $(APPDIR) build/zip/LightWriter-$(VERSION)/
	(printf '\357\273\277'; cat docs/ReadMe.txt) > build/zip/LightWriter-$(VERSION)/ReadMe.txt   # BOM つき（上と同じ理由）
	ditto -c -k --keepParent build/zip/LightWriter-$(VERSION) $(ZIP)
	@echo "できました：$(ZIP)"
