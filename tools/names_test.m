// names_test.m
// 見出しの「短い名前」を試す道具（画面は出さない）。iBook で make namestest、手元で make modern-namestest。
//   names_test 作業フォルダ
#import <Cocoa/Cocoa.h>
#include <unistd.h>
#ifdef __LP64__
#import <objc/runtime.h>
#else
#import <objc/objc-runtime.h>   // 10.4 SDK
#endif
#import "AWDocument.h"
#import "AWCardStore.h"
#import "AWCard.h"
#import "AWHeading.h"
#import "AWOutlineController.h"
#import "AWOutlineParser.h"
#import "AWDocxExporter.h"
#import "AWRtfExporter.h"
#import "AWGenkoView.h"
#import "AWWindowController.h"

static int failed = 0;
static void verify_(BOOL ok, const char *what)
{
    printf("%s %s\n", ok ? "ok" : "NG", what);
    if (!ok) failed++;
}
@interface NSObject (AWTest)
- (NSIndexSet *)namedHeadingLocations;
- (id)outlineView:(id)v objectValueForTableColumn:(id)c byItem:(id)i;
@end

static id ivar(id object, const char *name)
{
    void *value = NULL;
    object_getInstanceVariable(object, name, &value);
    return (id)value;
}
static NSString *U(const char *s) { return [NSString stringWithUTF8String:s]; }
// 一覧に出る名前を / でつなぐ
static NSString *shown(id wc)
{
    NSArray *list = [(AWOutlineController *)ivar(wc, "outlineController") headings];
    NSMutableArray *names = [NSMutableArray array];
    unsigned int i;
    for (i = 0; i < [list count]; i++) [names addObject:[(AWHeading *)[list objectAtIndex:i] displayName]];
    return [names componentsJoinedByString:U("|")];
}
static void expect(id wc, const char *want, const char *what)
{
    BOOL ok = [shown(wc) isEqualToString:U(want)];
    verify_(ok, what);
    if (!ok) printf("   want %s\n   got  %s\n", want, [shown(wc) UTF8String]);
}
static void rename_(id wc, int index, const char *name)
{
    id oc = ivar(wc, "outlineController");
    [wc outlineController:oc renameHeading:[[oc headings] objectAtIndex:index] to:U(name)];
}
// 本文の from を to に書き換えて、一覧を更新する
static void edit(id wc, const char *from, const char *to)
{
    NSTextView *tv = ivar(wc, "textView");
    NSRange r = [[[tv textStorage] string] rangeOfString:U(from)];
    if (r.location == NSNotFound) { verify_(NO, "edit: not found"); return; }
    if ([tv shouldChangeTextInRange:r replacementString:U(to)]) {
        [[tv textStorage] replaceCharactersInRange:r withString:U(to)];
        [tv didChangeText];
    }
    [wc flushHeadings];
}
static AWDocument *openDoc(NSString *path)
{
    AWDocument *d = [[AWDocument alloc] init];
    NSURL *url = [NSURL fileURLWithPath:path];
    [d setFileURL:url];
    [d readFromURL:url ofType:U("AWText") error:NULL];
    [d makeWindowControllers];
    return d;
}

int main(int argc, const char *argv[])
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    [NSApplication sharedApplication];
    NSString *dir = U(argv[1]);
    NSString *path = [dir stringByAppendingPathComponent:U("names.txt")];
    NSString *cards = [path stringByAppendingString:U(".cards")];
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *text = U("# 王宮への道は遠く、馬は三日も走り続けた。\n本文一。\n## 背景\n本文二。\n# 第二章\n## 背景\n本文三。\n### 背景\n■\n終わり。\n");
    [[text dataUsingEncoding:NSUTF8StringEncoding] writeToFile:path atomically:YES];
    if ([fm fileExistsAtPath:cards]) unlink([cards fileSystemRepresentation]);

    AWDocument *d = openDoc(path);
    id wc = [[d windowControllers] objectAtIndex:0];
    NSTextView *tv = ivar(wc, "textView");
    verify_(![fm fileExistsAtPath:cards], "開いただけでは .cards を作らない");

    rename_(wc, 0, "  王宮までの道中 ");
    expect(wc, "王宮までの道中|背景|第二章|背景|背景|", "短い名前が一覧に出る（前後の空白は取る）");
    verify_([[[tv textStorage] string] isEqualToString:text], "本文は変わらない");
    verify_([[(AWHeading *)[[ivar(wc, "outlineController") headings] objectAtIndex:0] title] hasPrefix:U("王宮への道は")], "見出しの文字は元のまま");
    verify_([fm fileExistsAtPath:cards], ".cards にすぐ保存する");
    rename_(wc, 3, "二章の背景");
    rename_(wc, 5, "区切り");
    expect(wc, "王宮までの道中|背景|第二章|二章の背景|背景|区切り", "同じ文字の見出しは別々に名前が付く");

    AWDocument *e = openDoc(path);
    expect([[e windowControllers] objectAtIndex:0], "王宮までの道中|背景|第二章|二章の背景|背景|区切り", "開き直しても残る");

    edit(wc, "第二章", "第二章　旅立ち");
    expect(wc, "王宮までの道中|背景|第二章　旅立ち|二章の背景|背景|区切り", "親の見出しを打ち直しても子の名前が残る");
    edit(wc, "馬は三日も", "馬は四日も");
    expect(wc, "王宮までの道中|背景|第二章　旅立ち|二章の背景|背景|区切り", "名前を付けた見出しを打ち直しても残る");
    edit(wc, "本文一。\n", "本文一。\n# 背景\n## 背景\n");
    expect(wc, "王宮までの道中|背景|背景|背景|第二章　旅立ち|二章の背景|背景|区切り", "見出しを足しても名前がずれない");
    edit(wc, "# 背景\n## 背景\n", "");
    expect(wc, "王宮までの道中|背景|第二章　旅立ち|二章の背景|背景|区切り", "足した見出しを消しても名前がずれない");
    edit(wc, "# 王宮への道は遠く、馬は四日も走り続けた。\n", "");
    expect(wc, "背景|第二章　旅立ち|二章の背景|背景|区切り", "見出しを切り取る");
    edit(wc, "終わり。\n", "終わり。\n## 王宮への道は遠く、馬は四日も走り続けた。\n");
    expect(wc, "背景|第二章　旅立ち|二章の背景|背景|区切り|王宮までの道中", "ほかの場所へ貼り付けると名前が戻る");
    edit(wc, "# 第二章　旅立ち\n## 背景\n本文三。\n", "## 背景\n本文三。\n# 第二章　旅立ち\n");
    expect(wc, "背景|二章の背景|第二章　旅立ち|背景|区切り|王宮までの道中", "見出しの順を入れ替えても名前がついていく");

    // 保存して開き直す
    verify_([d saveToURL:[NSURL fileURLWithPath:path] ofType:U("AWText") forSaveOperation:NSSaveOperation error:NULL], "保存できる");
    e = openDoc(path);
    expect([[e windowControllers] objectAtIndex:0], "背景|二章の背景|第二章　旅立ち|背景|区切り|王宮までの道中", "本文を書き換えて保存したあと開き直しても合う");

    // 取り消しとやり直し
    NSUndoManager *undo = [d undoManager];
    [undo removeAllActions];
    [undo setGroupsByEvent:NO];
    [undo beginUndoGrouping]; rename_(wc, 1, "別の名前"); [undo endUndoGrouping];
    [undo undo];
    expect(wc, "背景|二章の背景|第二章　旅立ち|背景|区切り|王宮までの道中", "⌘Z で前の名前に戻る");
    [undo redo];
    expect(wc, "背景|別の名前|第二章　旅立ち|背景|区切り|王宮までの道中", "⌘⇧Z でやり直せる");
    [undo beginUndoGrouping]; rename_(wc, 1, ""); [undo endUndoGrouping];
    expect(wc, "背景|背景|第二章　旅立ち|背景|区切り|王宮までの道中", "空にすると本文の見出しに戻る");
    [undo beginUndoGrouping]; rename_(wc, 2, "第二章　旅立ち"); [undo endUndoGrouping];
    verify_([(AWHeading *)[[ivar(wc, "outlineController") headings] objectAtIndex:2] shortName] == nil, "同じ文字を確定しても名前は付かない");

    [undo setGroupsByEvent:YES];

    // カードと一緒に保存しても両方残る
    AWCard *card = [AWCard card];
    [[d cardStore] addCard:card];
    [d cardsDidChange];
    AWCardStore *store = [[AWCardStore alloc] init];
    [store loadFromFile:cards];
    verify_([store count] == 1 && [[store headingNames] count] == 2, "カードと短い名前が両方保存される");

    // 保存した状態に戻す（.cards の名前を読み直す）
    edit(wc, "本文二。", "本文二二。");
    [d readFromURL:[NSURL fileURLWithPath:path] ofType:U("AWText") error:NULL];
    [wc flushHeadings];
    expect(wc, "背景|背景|第二章　旅立ち|背景|区切り|王宮までの道中", "保存した状態に戻しても名前が合う");

    // 書き出し（見出しを書き出さない）。短い名前を付けた行だけ本文として残る
    NSString *body = [[tv textStorage] string];
    NSIndexSet *keep = [(id)wc namedHeadingLocations];
    verify_([keep count] == 1, "残す行は 1 つ（文字の無い見出しは残さない）");
    NSString *rtf = [dir stringByAppendingPathComponent:U("names.rtf")];
    [AWRtfExporter exportText:body toPath:rtf layout:(AWExportLayout)0 font:(AWExportFont)0 includeHeadings:NO keepHeadings:keep
                 chapterBreak:YES fullWidth:NO ruby:YES error:NULL];
    NSAttributedString *rs = [[NSAttributedString alloc] initWithPath:rtf documentAttributes:NULL];
    NSString *out = [rs string];
    verify_([out rangeOfString:U("王宮への道は遠く、馬は四日も走り続けた。")].length > 0, "RTF：名前を付けた行が本文に残る");
    verify_([out rangeOfString:U("第二章")].length == 0 && [out rangeOfString:U("背景")].length == 0, "RTF：ほかの見出しは出ない");
    verify_([out rangeOfString:U("道中")].length == 0 && [out rangeOfString:U("#")].length == 0, "RTF：短い名前と記号は出ない");
    [AWRtfExporter exportText:body toPath:rtf layout:(AWExportLayout)0 font:(AWExportFont)0 includeHeadings:YES keepHeadings:keep
                 chapterBreak:YES fullWidth:NO ruby:YES error:NULL];
    rs = [[NSAttributedString alloc] initWithPath:rtf documentAttributes:NULL];
    verify_([[rs string] rangeOfString:U("第二章")].length > 0 && [[rs string] rangeOfString:U("王宮への道は")].length > 0
          && [[rs string] rangeOfString:U("道中")].length == 0, "RTF：見出しも書き出すと全部が本文のとおり出る");
    NSString *docx = [dir stringByAppendingPathComponent:U("names.docx")];
    verify_([AWDocxExporter exportText:body title:U("t") toPath:docx layout:(AWExportLayout)0 font:(AWExportFont)0 includeHeadings:NO
                        keepHeadings:keep chapterBreak:YES fullWidth:NO ruby:YES error:NULL], "Word に書き出せる");
    NSString *pdf = [dir stringByAppendingPathComponent:U("names.pdf")];
    verify_([AWGenkoView exportText:body title:U("t") toPath:pdf includeHeadings:NO keepHeadings:keep chapterBreak:YES ruby:YES
                            pages:NULL error:NULL], "原稿用紙に書き出せる");

    // 古い版の .cards（短い名前なし）と、形の壊れた項目
    NSDictionary *odd = [NSDictionary dictionaryWithObjectsAndKeys:[NSNumber numberWithInt:2], U("version"), [NSArray array], U("cards"),
                            [NSArray arrayWithObjects:U("x"), [NSDictionary dictionary], nil], U("headingNames"), nil];
    [odd writeToFile:cards atomically:YES];
    e = openDoc(path);
    expect([[e windowControllers] objectAtIndex:0], "背景|背景|第二章　旅立ち|背景||王宮への道は遠く、馬は四日も走り続けた。", "壊れた項目は読み飛ばす");

    printf("%s\n", failed ? "FAILED" : "ALL OK");
    fflush(stdout);
    [pool release];
    _exit(failed ? 1 : 0);
}
