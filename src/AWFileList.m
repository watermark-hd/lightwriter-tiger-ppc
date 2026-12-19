// AWFileList.m

#import "AWFileList.h"
#import "AWDocument.h"
#import "AWCommon.h"

@interface AWFileListController (Private)
- (void)rowClicked:(id)sender;
- (void)openSelectedRow:(id)sender;
- (void)openRow:(int)row;
@end

// 原稿の一覧の表。Return で選んだ原稿を開き、夜の紙の色では見出し一覧と同じように描く
@interface AWFileTableView : NSTableView
@end

@implementation AWFileTableView
// Return（とテンキーの Enter）で、選んでいる原稿を開く
- (void)keyDown:(NSEvent *)event
{
    unsigned short code = [event keyCode];
    if ((code == 36 || code == 76) && [self selectedRow] >= 0) {
        [[self target] performSelector:@selector(openSelectedRow:) withObject:self];
        return;
    }
    [super keyDown:event];
}

// 夜の紙の色では、字が太って見えないように細く描く
- (void)drawRect:(NSRect)rect
{
    BOOL thin = AWBeginThinText();
    [super drawRect:rect];
    AWEndThinText(thin);
}

// 夜の紙の色では、選んだ行の帯を紺に合う色で塗る
- (void)highlightSelectionInClipRect:(NSRect)clipRect
{
    if (![AWDocument isNightPaper]) {
        [super highlightSelectionInClipRect:clipRect];
        return;
    }
    int row = [self selectedRow];
    if (row < 0) {
        return;
    }
    [[AWDocument selectionColor] set];
    NSRectFill(NSIntersectionRect([self rectOfRow:row], clipRect));
}

// メタル調のウインドウでも、一覧をつまんだときにウインドウが動かないようにする
- (BOOL)mouseDownCanMoveWindow
{
    return NO;
}
@end

// 1 行の文字の部品。選んだ行の帯は、夜は紺に合う色にする
@interface AWFileCell : NSTextFieldCell
@end
@implementation AWFileCell
- (NSColor *)highlightColorWithFrame:(NSRect)cellFrame inView:(NSView *)controlView
{
    if ([AWDocument isNightPaper]) {
        return [AWDocument selectionColor];
    }
    return [super highlightColorWithFrame:cellFrame inView:controlView];
}
@end

// 名前順の並べ方（大文字・小文字を区別せず、「第2章」が「第10章」より前に来るように数を数として比べる）
static NSInteger AWCompareByName(id a, id b, void *context)
{
    return [[a lastPathComponent] compare:[b lastPathComponent]
                                  options:(NSCaseInsensitiveSearch | NSNumericSearch)];
}

// 新しく書いた順（更新日の新しいものが上）。context は「場所 → 更新日」の辞書
static NSInteger AWCompareByDate(id a, id b, void *context)
{
    NSDictionary *dates = (NSDictionary *)context;
    NSDate *da = [dates objectForKey:a];
    NSDate *db = [dates objectForKey:b];
    if (da != nil && db != nil) {
        NSComparisonResult result = [db compare:da];   // 新しいほうを先に
        if (result != NSOrderedSame) {
            return result;
        }
    }
    return AWCompareByName(a, b, NULL);
}

@implementation AWFileListController

+ (BOOL)isManuscriptPath:(NSString *)path
{
    NSString *name = [path lastPathComponent];
    if ([name length] == 0 || [name hasPrefix:@"."]) {
        return NO;   // 隠しファイル
    }
    NSString *extension = [[name pathExtension] lowercaseString];
    return [extension isEqualToString:@"txt"] || [extension isEqualToString:@"text"]
        || [extension isEqualToString:@"md"] || [extension isEqualToString:@"markdown"];
}

+ (NSArray *)manuscriptPathsInFolder:(NSString *)aFolder
{
    if (aFolder == nil) {
        return [NSArray array];
    }
    NSFileManager *manager = [NSFileManager defaultManager];
    NSArray *names = [manager directoryContentsAtPath:aFolder];
    NSMutableArray *result = [NSMutableArray arrayWithCapacity:[names count]];
    BOOL byDate = [[NSUserDefaults standardUserDefaults] boolForKey:AW_KEY_FILE_SORT_BY_DATE];
    NSMutableDictionary *dates = byDate ? [NSMutableDictionary dictionary] : nil;
    unsigned int i;
    for (i = 0; i < [names count]; i++) {
        NSString *path = [aFolder stringByAppendingPathComponent:[names objectAtIndex:i]];
        if (![self isManuscriptPath:path]) {
            continue;
        }
        NSDictionary *attributes = [manager fileAttributesAtPath:path traverseLink:YES];
        if (attributes == nil || ![[attributes fileType] isEqualToString:NSFileTypeRegular]) {
            continue;   // フォルダや壊れた別名は出さない
        }
        [result addObject:path];
        if (byDate) {
            NSDate *date = [attributes fileModificationDate];
            if (date != nil) {
                [dates setObject:date forKey:path];
            }
        }
    }
    if (byDate) {
        return [result sortedArrayUsingFunction:AWCompareByDate context:dates];
    }
    return [result sortedArrayUsingFunction:AWCompareByName context:NULL];
}

+ (NSString *)titleOfPath:(NSString *)path
{
    return [[path lastPathComponent] stringByDeletingPathExtension];
}

- (void)dealloc
{
    [folder release];
    [currentPath release];
    [paths release];
    [sameTitles release];
    [super dealloc];
}

- (NSScrollView *)makeListWithFrame:(NSRect)frame
{
    NSScrollView *scrollView = [[[NSScrollView alloc] initWithFrame:frame] autorelease];
    [scrollView setHasVerticalScroller:YES];
    [scrollView setHasHorizontalScroller:NO];
    [scrollView setAutohidesScrollers:YES];
    [scrollView setBorderType:NSNoBorder];

    NSRect inner = NSMakeRect(0, 0, [scrollView contentSize].width, [scrollView contentSize].height);
    tableView = [[AWFileTableView alloc] initWithFrame:inner];

    NSTableColumn *column = [(NSTableColumn *)[NSTableColumn alloc] initWithIdentifier:@"title"];
    [column setEditable:NO];
    [column setWidth:inner.size.width];
    [column setResizingMask:NSTableColumnAutoresizingMask];
    AWFileCell *cell = [[[AWFileCell alloc] initTextCell:@""] autorelease];
    [cell setEditable:NO];
    [cell setFont:[NSFont systemFontOfSize:[AWDocument paneFontSize]]];
    [cell setLineBreakMode:NSLineBreakByTruncatingTail];   // 長い名前は末尾を「…」に
    [column setDataCell:cell];
    [tableView addTableColumn:column];
    [column release];

    [tableView setHeaderView:nil];
    [tableView setColumnAutoresizingStyle:NSTableViewUniformColumnAutoresizingStyle];
    [tableView setRowHeight:[AWDocument paneFontSize] + 6.0f];   // 見出し一覧より少しゆったり（12 ポイントで 18）
    [tableView setAllowsMultipleSelection:NO];
    [tableView setAllowsEmptySelection:YES];
    [tableView setFocusRingType:NSFocusRingTypeNone];
    [tableView setBackgroundColor:[AWDocument outlineBackgroundColor]];
    [tableView setDataSource:(id)self];
    [tableView setDelegate:(id)self];
    AWUsePlainTableStyle(tableView);
    [tableView setTarget:self];
    [tableView setAction:@selector(rowClicked:)];

    // 右クリックのメニュー：並べ方と、Finder で開く
    NSMenu *menu = [[[NSMenu alloc] initWithTitle:@""] autorelease];
    NSMenuItem *item;
    item = [menu addItemWithTitle:AWStr("名前順に並べる") action:@selector(sortByName:) keyEquivalent:@""];
    [item setTarget:self];
    item = [menu addItemWithTitle:AWStr("新しく書いた順に並べる") action:@selector(sortByDate:) keyEquivalent:@""];
    [item setTarget:self];
    [menu addItem:[NSMenuItem separatorItem]];
    item = [menu addItemWithTitle:AWStr("Finder でフォルダを開く") action:@selector(showInFinder:) keyEquivalent:@""];
    [item setTarget:self];
    [tableView setMenu:menu];

    [scrollView setDocumentView:tableView];
    [scrollView setBackgroundColor:[AWDocument outlineBackgroundColor]];
    [tableView release];   // scrollView が持つ
    return scrollView;
}

- (void)setDelegate:(id)aDelegate
{
    delegate = aDelegate;
}

- (NSString *)folder
{
    return folder;
}

- (void)setFolder:(NSString *)aFolder currentPath:(NSString *)aPath
{
    if (aFolder != folder) {
        [folder release];
        folder = [aFolder copy];
    }
    if (aPath != currentPath) {
        [currentPath release];
        currentPath = [[aPath stringByStandardizingPath] copy];
    }
    [self reload];
}

- (void)reload
{
    NSArray *newPaths = [[self class] manuscriptPathsInFolder:folder];
    [paths release];
    paths = [newPaths retain];

    // 拡張子を取ると同じ名前になる原稿を探しておく（見分けられるよう、それだけは拡張子も出す）
    NSMutableSet *seen = [NSMutableSet set];
    NSMutableSet *same = [NSMutableSet set];
    unsigned int n;
    for (n = 0; n < [paths count]; n++) {
        NSString *title = [[self class] titleOfPath:[paths objectAtIndex:n]];
        if ([seen containsObject:title]) {
            [same addObject:title];
        }
        [seen addObject:title];
    }
    [sameTitles release];
    sameTitles = [same copy];
    [tableView reloadData];

    // 今の原稿を選んだ状態にして、見える位置に出す
    int row = -1;
    unsigned int i;
    for (i = 0; i < [paths count]; i++) {
        if ([[[paths objectAtIndex:i] stringByStandardizingPath] isEqualToString:currentPath]) {
            row = (int)i;
            break;
        }
    }
    if (row >= 0) {
        [tableView selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];   // 10.3 から使える書き方
        [tableView scrollRowToVisible:row];
    } else {
        [tableView deselectAll:nil];
    }
}

- (void)applyAppearance
{
    [tableView setBackgroundColor:[AWDocument outlineBackgroundColor]];
    [[tableView enclosingScrollView] setBackgroundColor:[AWDocument outlineBackgroundColor]];
    float height = [AWDocument paneFontSize] + 6.0f;
    if (fabs([tableView rowHeight] - height) > 0.1) {
        [tableView setRowHeight:height];
    }
    [tableView setNeedsDisplay:YES];
}

- (void)detach
{
    delegate = nil;
    [tableView setDataSource:nil];
    [tableView setDelegate:nil];
    [tableView setTarget:nil];
}

#pragma mark 操作

// クリックされた行の原稿を開く（行の無いところのクリックは何もしない）
- (void)rowClicked:(id)sender
{
    [self openRow:[tableView clickedRow]];
}

// Return：選んでいる行の原稿を開く
- (void)openSelectedRow:(id)sender
{
    [self openRow:[tableView selectedRow]];
}

- (void)openRow:(int)row
{
    if (row < 0 || row >= (int)[paths count]) {
        return;
    }
    NSString *path = [paths objectAtIndex:row];
    if ([[path stringByStandardizingPath] isEqualToString:currentPath]) {
        return;   // 今の原稿
    }
    [delegate fileList:self didChoosePath:path];
}

- (void)sortByName:(id)sender
{
    [[NSUserDefaults standardUserDefaults] setBool:NO forKey:AW_KEY_FILE_SORT_BY_DATE];
    [self reload];
}

- (void)sortByDate:(id)sender
{
    [[NSUserDefaults standardUserDefaults] setBool:YES forKey:AW_KEY_FILE_SORT_BY_DATE];
    [self reload];
}

- (void)showInFinder:(id)sender
{
    if (folder == nil) {
        return;
    }
    if (currentPath != nil && [[NSFileManager defaultManager] fileExistsAtPath:currentPath]) {
        [[NSWorkspace sharedWorkspace] selectFile:currentPath inFileViewerRootedAtPath:@""];
    } else {
        [[NSWorkspace sharedWorkspace] openFile:folder];
    }
}

// 右クリックのメニューの印（今の並べ方に ✓）
- (BOOL)validateMenuItem:(NSMenuItem *)item
{
    BOOL byDate = [[NSUserDefaults standardUserDefaults] boolForKey:AW_KEY_FILE_SORT_BY_DATE];
    if ([item action] == @selector(sortByName:)) {
        [item setState:byDate ? NSOffState : NSOnState];
    } else if ([item action] == @selector(sortByDate:)) {
        [item setState:byDate ? NSOnState : NSOffState];
    } else if ([item action] == @selector(showInFinder:)) {
        return folder != nil;
    }
    return YES;
}

#pragma mark NSTableView の data source と delegate

- (NSInteger)numberOfRowsInTableView:(NSTableView *)aTableView
{
    return (int)[paths count];
}

- (id)tableView:(NSTableView *)aTableView objectValueForTableColumn:(NSTableColumn *)column row:(NSInteger)row
{
    if (row < 0 || row >= (int)[paths count]) {
        return @"";
    }
    NSString *path = [paths objectAtIndex:row];
    NSString *title = [[self class] titleOfPath:path];
    if ([sameTitles containsObject:title]) {
        return [path lastPathComponent];   // 第1章.txt と 第1章.md
    }
    return title;
}

// 長くて「…」で切れている名前は、マウスを置くと全部出す（見出し一覧と同じ。2026-12-20）
- (NSString *)tableView:(NSTableView *)aTableView toolTipForCell:(NSCell *)cell rect:(NSRectPointer)rect
            tableColumn:(NSTableColumn *)column row:(NSInteger)row mouseLocation:(NSPoint)mouseLocation
{
    NSString *title = [self tableView:aTableView objectValueForTableColumn:column row:row];
    return AWTitleIsCut(title, [cell font], rect->size.width) ? title : nil;
}

- (BOOL)tableView:(NSTableView *)aTableView shouldShowCellExpansionForTableColumn:(NSTableColumn *)column row:(NSInteger)row
{
    return NO;   // 10.6 以降が自動で出すものと二重にしない
}

// 今の原稿は太字。文字の色は見出し一覧と同じ（夜は生成り）
- (void)tableView:(NSTableView *)aTableView willDisplayCell:(id)cell
   forTableColumn:(NSTableColumn *)column row:(NSInteger)row
{
    BOOL current = (row >= 0 && row < (int)[paths count]
                    && [[[paths objectAtIndex:row] stringByStandardizingPath] isEqualToString:currentPath]);
    float size = [AWDocument paneFontSize];
    [cell setFont:current ? [NSFont boldSystemFontOfSize:size] : [NSFont systemFontOfSize:size]];
    [cell setTextColor:[AWDocument paneTextColor]];
}

@end
