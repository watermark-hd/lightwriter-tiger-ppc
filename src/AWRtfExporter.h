// AWRtfExporter.h
// 本文を RTF（リッチテキスト）に書き出すクラス（画面は持たない）。
// Word 2004 など、.docx を開けない古いワープロ向け。体裁・フォントは AWDocxExporter と同じものを使う。
//
// RTF は「{\rtf1 … }」で囲んだ、文字だけで書いた書類。
//   フォントの一覧（\fonttbl）、書式の一覧（\stylesheet）、用紙と余白（\paperw など）、
//   縦書き（\stextflow1）、ページ番号（\footer）、そのあとに段落（\pard … \par）を並べる。
//   日本語は「\u（文字の番号）?」の形で書く（? は \u を読めないソフト用の代わりの文字）。

#import <Foundation/Foundation.h>
#import "AWDocxExporter.h"

@interface AWRtfExporter : NSObject
{
}

// 引数の意味は AWDocxExporter の exportText:… と同じ
+ (BOOL)exportText:(NSString *)text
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
