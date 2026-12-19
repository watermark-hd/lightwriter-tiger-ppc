// genko_test.m
// 原稿用紙 PDF の書き出し（AWGenkoView）を画面なしで試す道具。iBook で make genkotest で使う。
//   build/genko_test 原稿.txt 出力.pdf
#import <Cocoa/Cocoa.h>
#import "AWGenkoView.h"
int main(int argc, const char *argv[])
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    [NSApplication sharedApplication];
    NSString *text = [NSString stringWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]
                                               encoding:NSUTF8StringEncoding error:NULL];
    unsigned int pages = 0;
    NSString *message = nil;
    BOOL ok = [AWGenkoView exportText:text title:@"testdata" toPath:[NSString stringWithUTF8String:argv[2]]
                      includeHeadings:YES keepHeadings:nil chapterBreak:YES ruby:YES pages:&pages error:&message];
    printf("%s %u pages %s\n", ok ? "ok" : "NG", pages, message ? [message UTF8String] : "");
    [pool release];
    return ok ? 0 : 1;
}
