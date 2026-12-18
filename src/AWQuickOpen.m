// AWQuickOpen.m

#import "AWQuickOpen.h"
#import "AWFileList.h"
#import "AWDiary.h"
#import "AWCommon.h"

@interface AWQuickOpen (Private)
- (void)filter;
- (void)finishWithPath:(NSString *)path;
- (void)openClicked:(id)sender;
- (void)cancelClicked:(id)sender;
- (void)moveSelectionBy:(int)delta;
@end

@implementation AWQuickOpen

+ (NSArray *)candidatesForFolder:(NSString *)aFolder currentPath:(NSString *)currentPath
{
    NSMutableArray *result = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    if (currentPath != nil) {
        [seen addObject:[currentPath stringByStandardizingPath]];
    }

    // 1. 同じフォルダの原稿（一覧と同じ並べ方）
    NSArray *local = [AWFileListController manuscriptPathsInFolder:aFolder];
    unsigned int i;
    for (i = 0; i < [local count]; i++) {
        NSString *path = [[local objectAtIndex:i] stringByStandardizingPath];
        if (![seen containsObject:path]) {
            [seen addObject:path];
            [result addObject:path];
        }
    }

    // 2. 最近使った原稿（新しい順。日記の日のファイルと、もう無いファイルは除く）
    NSFileManager *manager = [NSFileManager defaultManager];
    NSArray *recent = [[NSDocumentController sharedDocumentController] recentDocumentURLs];
    for (i = 0; i < [recent count]; i++) {
        NSURL *url = [recent objectAtIndex:i];
        if (![url isFileURL]) {
            continue;
        }
        NSString *path = [[url path] stringByStandardizingPath];
        if ([seen containsObject:path] || [AWDiary isDiaryFile:path]
            || ![AWFileListController isManuscriptPath:path] || ![manager fileExistsAtPath:path]) {
            continue;
        }
        [seen addObject:path];
        [result addObject:path];
    }
    return result;
}

- (id)initWithCandidates:(NSArray *)paths folder:(NSString *)aFolder
{
    self = [super init];
    if (self == nil) {
        return nil;
    }
    candidates = [paths retain];
    matches = [paths retain];
    folder = [[aFolder stringByStandardizingPath] copy];

    panel = [[NSPanel alloc] initWithContentRect:NSMakeRect(0, 0, 400, 300)
                                       styleMask:NSTitledWindowMask
                                         backing:NSBackingStoreBuffered
                                           defer:YES];
    NSView *content = [panel contentView];

    NSTextField *title = [[[NSTextField alloc] initWithFrame:NSMakeRect(20, 266, 360, 18)] autorelease];
    [title setEditable:NO];
    [title setSelectable:NO];
    [title setBordered:NO];
    [title setDrawsBackground:NO];
    [title setFont:[NSFont boldSystemFontOfSize:13.0]];
    [title setStringValue:AWStr("原稿をすばやく開く")];
    [content addSubview:title];

    // 名前を打つ欄（打つたびに候補を絞る。↑↓・Return・Esc は delegate で受け取る）
    searchField = [[[NSTextField alloc] initWithFrame:NSMakeRect(20, 232, 360, 22)] autorelease];
    [searchField setDelegate:(id)self];
    [content addSubview:searchField];

    NSScrollView *scrollView = [[[NSScrollView alloc] initWithFrame:NSMakeRect(20, 56, 360, 166)] autorelease];
    [scrollView setHasVerticalScroller:YES];
    [scrollView setHasHorizontalScroller:NO];
    [scrollView setAutohidesScrollers:YES];
    [scrollView setBorderType:NSBezelBorder];
    NSSize size = [scrollView contentSize];
    tableView = [[NSTableView alloc] initWithFrame:NSMakeRect(0, 0, size.width, size.height)];
    NSTableColumn *column = [(NSTableColumn *)[NSTableColumn alloc] initWithIdentifier:@"title"];
    [column setEditable:NO];
    [column setWidth:size.width];
    [column setResizingMask:NSTableColumnAutoresizingMask];
    [[column dataCell] setLineBreakMode:NSLineBreakByTruncatingTail];
    [tableView addTableColumn:column];
    [column release];
    [tableView setHeaderView:nil];
    [tableView setRowHeight:18.0];
    [tableView setAllowsEmptySelection:YES];
    [tableView setAllowsMultipleSelection:NO];
    [tableView setDataSource:(id)self];
    [tableView setTarget:self];
    [tableView setDoubleAction:@selector(openClicked:)];
    [scrollView setDocumentView:tableView];
    [tableView release];   // scrollView が持つ
    [content addSubview:scrollView];

    NSButton *cancel = [[[NSButton alloc] initWithFrame:NSMakeRect(206, 12, 90, 32)] autorelease];
    [cancel setBezelStyle:NSRoundedBezelStyle];
    [cancel setTitle:AWStr("キャンセル")];
    [cancel setKeyEquivalent:@"\033"];   // esc
    [cancel setTarget:self];
    [cancel setAction:@selector(cancelClicked:)];
    [content addSubview:cancel];

    NSButton *open = [[[NSButton alloc] initWithFrame:NSMakeRect(296, 12, 90, 32)] autorelease];
    [open setBezelStyle:NSRoundedBezelStyle];
    [open setTitle:AWStr("開く")];
    [open setKeyEquivalent:@"\r"];
    [open setTarget:self];
    [open setAction:@selector(openClicked:)];
    [content addSubview:open];

    [panel setInitialFirstResponder:searchField];
    [self filter];
    return self;
}

- (void)dealloc
{
    [panel release];
    [candidates release];
    [matches release];
    [folder release];
    [super dealloc];
}

- (void)setDelegate:(id)aDelegate
{
    delegate = aDelegate;
}

- (void)beginSheetForWindow:(NSWindow *)window
{
    [NSApp beginSheet:panel modalForWindow:window modalDelegate:nil didEndSelector:NULL contextInfo:NULL];
}

#pragma mark 絞り込み

// 打った文字を名前に含む原稿だけにする（大文字・小文字は区別しない）。いちばん上の候補を選んでおく
- (void)filter
{
    NSString *query = [[searchField stringValue]
                          stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    NSArray *result = candidates;
    if ([query length] > 0) {
        NSMutableArray *found = [NSMutableArray array];
        unsigned int i;
        for (i = 0; i < [candidates count]; i++) {
            NSString *path = [candidates objectAtIndex:i];
            NSString *name = [path lastPathComponent];
            if ([name rangeOfString:query options:NSCaseInsensitiveSearch].location != NSNotFound) {
                [found addObject:path];
            }
        }
        result = found;
    }
    [matches release];
    matches = [result retain];
    [tableView reloadData];
    if ([matches count] > 0) {
        [tableView selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
        [tableView scrollRowToVisible:0];
    } else {
        [tableView deselectAll:nil];
    }
}

- (void)moveSelectionBy:(int)delta
{
    int count = (int)[matches count];
    if (count == 0) {
        return;
    }
    int row = [tableView selectedRow] + delta;
    row = MAX(0, MIN(count - 1, row));
    [tableView selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
    [tableView scrollRowToVisible:row];
}

// 名前の欄で打たれた文字が変わった
- (void)controlTextDidChange:(NSNotification *)notification
{
    [self filter];
}

// 名前の欄で ↑↓・Return・Esc が押されたとき（名前の欄に入力先を置いたまま、一覧を動かす）
- (BOOL)control:(NSControl *)control textView:(NSTextView *)textView doCommandBySelector:(SEL)command
{
    if (command == @selector(moveUp:)) {
        [self moveSelectionBy:-1];
        return YES;
    }
    if (command == @selector(moveDown:)) {
        [self moveSelectionBy:1];
        return YES;
    }
    if (command == @selector(insertNewline:)) {
        [self openClicked:nil];
        return YES;
    }
    // Esc は Tiger では complete:（入力の補完）になることがあるので両方受ける
    if (command == @selector(cancelOperation:) || command == @selector(complete:)) {
        [self cancelClicked:nil];
        return YES;
    }
    return NO;
}

#pragma mark ボタン

- (void)openClicked:(id)sender
{
    int row = [tableView selectedRow];
    if (row < 0 || row >= (int)[matches count]) {
        NSBeep();   // 候補が無い
        return;
    }
    [self finishWithPath:[matches objectAtIndex:row]];
}

- (void)cancelClicked:(id)sender
{
    [self finishWithPath:nil];
}

- (void)finishWithPath:(NSString *)path
{
    [[path retain] autorelease];
    [[self retain] autorelease];   // delegate が self を手放しても、この処理の終わりまでは残す
    [NSApp endSheet:panel];
    [panel orderOut:nil];
    [delegate quickOpen:self didChoosePath:path];
}

#pragma mark NSTableView の data source

- (NSInteger)numberOfRowsInTableView:(NSTableView *)aTableView
{
    return (int)[matches count];
}

// 名前（拡張子なし）。ほかのフォルダの原稿は「— フォルダ名」を灰色で添える
- (id)tableView:(NSTableView *)aTableView objectValueForTableColumn:(NSTableColumn *)column row:(NSInteger)row
{
    if (row < 0 || row >= (int)[matches count]) {
        return @"";
    }
    NSString *path = [matches objectAtIndex:row];
    NSString *title = [AWFileListController titleOfPath:path];
    NSString *parent = [path stringByDeletingLastPathComponent];
    if (folder != nil && [parent isEqualToString:folder]) {
        return title;
    }
    // 書式つきの文字は字の大きさを指定しないと Helvetica 12 になるので、一覧のほかの行と同じ字にそろえる
    NSFont *font = [[column dataCell] font];
    NSDictionary *plain = [NSDictionary dictionaryWithObject:font forKey:NSFontAttributeName];
    NSMutableAttributedString *text = [[[NSMutableAttributedString alloc] initWithString:title
                                                                              attributes:plain] autorelease];
    NSDictionary *gray = [NSDictionary dictionaryWithObjectsAndKeys:
                                          [NSColor grayColor], NSForegroundColorAttributeName,
                                          font, NSFontAttributeName, nil];
    // gcc-4.0 では @"…" に日本語や記号（—）を書けないので、UTF-8 の C 文字列から作る
    NSString *note = [[NSString stringWithUTF8String:"  \xE2\x80\x94 "] stringByAppendingString:[parent lastPathComponent]];
    [text appendAttributedString:[[[NSAttributedString alloc] initWithString:note attributes:gray] autorelease]];
    return text;
}

@end
