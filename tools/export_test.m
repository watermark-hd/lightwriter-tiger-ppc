// export_test.m
// Word 書き出し（AWDocxExporter）を画面なしで試す道具。iBook で make exporttest で使う。
//   build/export_test 原稿.txt 出力フォルダ  →  test0.docx（A4 縦書き）test1.docx（文庫風・章で改ページ）test2.docx（A4 横書き）
#import <Foundation/Foundation.h>
#import "AWDocxExporter.h"
#import "AWRtfExporter.h"
int main(int argc, const char *argv[]) {
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSString *text = [NSString stringWithContentsOfFile:[NSString stringWithUTF8String:argv[1]] encoding:NSUTF8StringEncoding error:NULL];
    int i;
    for (i = 0; i < 3; i++) {
        NSString *msg = nil;
        NSString *out = [NSString stringWithFormat:@"%s/test%d.docx", argv[2], i];
        BOOL ok = [AWDocxExporter exportText:text title:@"test" toPath:out layout:(AWExportLayout)i font:(AWExportFont)(i == 2 ? AWFontMS : AWFontHiragino) includeHeadings:YES keepHeadings:nil chapterBreak:(i==1) fullWidth:YES ruby:YES error:&msg];
        printf("%d %s %s\n", i, ok ? "ok" : "NG", msg ? [msg UTF8String] : "");
        NSString *rtfOut = [NSString stringWithFormat:@"%s/test%d.rtf", argv[2], i];
        ok = [AWRtfExporter exportText:text toPath:rtfOut layout:(AWExportLayout)i font:(AWExportFont)(i == 2 ? AWFontMS : AWFontHiragino)
                       includeHeadings:YES keepHeadings:nil chapterBreak:(i==1) fullWidth:YES ruby:YES error:&msg];
        printf("%d rtf %s\n", i, ok ? "ok" : "NG");
    }
    [pool release];
    return 0;
}
