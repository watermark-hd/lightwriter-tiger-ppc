// AWDocxExporter.h
// 本文を Word の書類（.docx）に書き出すクラス（画面は持たない。後で PDF や .odt の書き出しを足すときの手本）。
//
// .docx は、いくつかの XML（文字で書いた設計図）を zip でまとめたもの。
//   [Content_Types].xml      … 中に何が入っているかの一覧
//   _rels/.rels              … 本体（word/document.xml）の場所
//   docProps/core.xml        … 題名など
//   word/document.xml        … 本文。最後の sectPr に用紙の大きさ・余白・縦書き（tbRl）を書く
//   word/styles.xml          … 文字の大きさ・フォント・見出しの書式
//   word/footer1.xml         … ページ番号
//   word/_rels/document.xml.rels … styles と footer の場所
// zip は OS についている /usr/bin/zip を使う（Tiger にもある）。

#import <Foundation/Foundation.h>

// 体裁
typedef enum {
    AWLayoutA4Vertical = 0,   // A4 縦置き・縦書き（書類）
    AWLayoutBunko = 1,        // 文庫風（A6・縦書き）
    AWLayoutA4Horizontal = 2  // A4 縦置き・横書き
} AWExportLayout;

// フォント
typedef enum {
    AWFontHiragino = 0,   // ヒラギノ明朝（見出しはヒラギノ角ゴ）。Mac 向け
    AWFontMS = 1          // ＭＳ 明朝（見出しは ＭＳ ゴシック）。Windows・編集者に送る向け
} AWExportFont;

// 用紙と文字の設定（RTF の書き出し AWRtfExporter でも使う）。
// 長さの単位：twip（1/20 ポイント。1 mm ≒ 56.7 twip）、文字の大きさは半ポイント
typedef struct {
    int pageWidth, pageHeight;                     // 用紙（twip）
    int marginTop, marginBottom, marginLeft, marginRight;
    int fontSize;                                  // 本文の文字（半ポイント。21 = 10.5 pt）
    int linePitch;                                 // 行の送り（twip）
    BOOL vertical;                                 // 縦書きなら YES
} AWPageSetup;

@interface AWDocxExporter : NSObject
{
}

// 体裁の名前（ポップアップに並べる。番号が AWExportLayout）
+ (NSArray *)layoutNames;

// フォントの名前（ポップアップに並べる。番号が AWExportFont）
+ (NSArray *)fontNames;

// 体裁の用紙と文字の設定
+ (AWPageSetup)pageSetupForLayout:(AWExportLayout)layout;

// 本文と見出しのフォントの名前（書き出している Mac に合わせて選ぶ）
+ (NSString *)bodyFontNameFor:(AWExportFont)font;
+ (NSString *)headingFontNameFor:(AWExportFont)font;

// 半角の英数字と記号を全角にする（縦書きで横に寝ないように）。半角の空白は全角の空白にする
+ (NSString *)fullWidthString:(NSString *)text;

// 段落 line を、ふつうの文字とルビつきの文字の切れはし（AWRuby の形）に分ける。
// ruby が NO なら《》はそのまま。fullWidth が YES なら、文字もルビも全角にする
+ (NSArray *)segmentsForLine:(NSString *)line ruby:(BOOL)ruby fullWidth:(BOOL)fullWidth;

// text を path に書き出す。うまくいかなければ NO を返し、message に日本語の理由を入れる。
//   includeHeadings … 見出しの行も書き出す（NO なら見出しは目印として使うだけで、原稿には出さない）
//   keepHeadings    … includeHeadings が NO でも本文として残す見出し行の位置（短い名前を付けた行。nil でもよい）
//   chapterBreak    … 大見出しの前で改ページする
//   fullWidth       … 縦書きのとき、半角の英数字を全角にする
//   ruby            … 「漢字《かんじ》」「｜親文字《おやもじ》」をルビ（ふりがな）にする
+ (BOOL)exportText:(NSString *)text
             title:(NSString *)title
            toPath:(NSString *)path
            layout:(AWExportLayout)layout
              font:(AWExportFont)font
   includeHeadings:(BOOL)includeHeadings
      keepHeadings:(NSIndexSet *)keepHeadings
      chapterBreak:(BOOL)chapterBreak
         fullWidth:(BOOL)fullWidth
              ruby:(BOOL)ruby
             error:(NSString **)message;

@end
