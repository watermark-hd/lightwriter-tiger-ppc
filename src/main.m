// main.m
// アプリの入口。nib を使わないので、メニューを作ってから実行ループを始める。

#import <Cocoa/Cocoa.h>
#import "AWAppDelegate.h"

int main(int argc, const char *argv[])
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];

    [NSApplication sharedApplication];

    AWAppDelegate *delegate = [[AWAppDelegate alloc] init];
    [NSApp setDelegate:(id)delegate];
    [delegate buildMainMenu];   // メニューは起動完了より前に作る必要がある

    [NSApp run];

    [delegate release];
    [pool release];
    return 0;
}
