// AWOutlineController.m

#import "AWOutlineController.h"
#import "AWOutlineParser.h"
#import "AWHeading.h"
#import "AWCommon.h"

@interface AWOutlineController (Private)
- (void)expandItemsIn:(NSArray *)items;
- (void)rowClicked:(id)sender;
- (void)rowDoubleClicked:(id)sender;
- (void)renameLater:(NSDictionary *)request;
- (void)updateLocalHeadings;
@end

// 名前の書き換えで Return や Tab を押したとき、次の行の書き換えに進まないようにした一覧。
// （そのままだと、書き換えたあと一覧を作り直す途中で別の行が書き換え状態になり、固まることがある）
@interface AWOutlineView : NSOutlineView
@end

@implementation AWOutlineView
- (void)textDidEndEditing:(NSNotification *)notification
{
    int movement = [[[notification userInfo] objectForKey:@"NSTextMovement"] intValue];
    if (movement == NSReturnTextMovement || movement == NSTabTextMovement || movement == NSBacktabTextMovement) {
        // 「どこにも進まない」終わり方に置き換える
        NSMutableDictionary *info = [[[notification userInfo] mutableCopy] autorelease];
        [info setObject:[NSNumber numberWithInt:NSIllegalTextMovement] forKey:@"NSTextMovement"];
        notification = [NSNotification notificationWithName:[notification name]
                                                     object:[notification object]
                                                   userInfo:info];
        [super textDidEndEditing:notification];
        [[self window] makeFirstResponder:self];
        return;
    }
    [super textDidEndEditing:notification];
}
@end

@implementation AWOutlineController

- (id)init
{
    self = [super init];
    if (self != nil) {
        collapsedPaths = [[NSMutableSet alloc] init];
    }
    return self;
}

- (void)dealloc
{
    [headings release];
    [localHeadings release];
    [rootHeadings release];
    [collapsedPaths release];
    [super dealloc];
}

- (NSScrollView *)makeOutlinePaneWithFrame:(NSRect)frame
{
    NSScrollView *scrollView = [[[NSScrollView alloc] initWithFrame:frame] autorelease];
    [scrollView setHasVerticalScroller:YES];
    [scrollView setHasHorizontalScroller:NO];
    [scrollView setAutohidesScrollers:YES];
    [scrollView setBorderType:NSNoBorder];

    NSRect inner = NSMakeRect(0, 0, [scrollView contentSize].width, [scrollView contentSize].height);
    outlineView = [[AWOutlineView alloc] initWithFrame:inner];

    NSTableColumn *column = [(NSTableColumn *)[NSTableColumn alloc] initWithIdentifier:@"title"];
    [column setEditable:YES];   // 実際に書き換えてよいかは shouldEditTableColumn: で決める
    [column setWidth:inner.size.width];
    [column setResizingMask:NSTableColumnAutoresizingMask];
    NSCell *cell = [column dataCell];
    [cell setFont:[NSFont systemFontOfSize:12.0]];
    [cell setLineBreakMode:NSLineBreakByTruncatingTail];   // 長い見出しは末尾を「…」に
    [outlineView addTableColumn:column];
    [outlineView setOutlineTableColumn:column];
    [column release];

    [outlineView setHeaderView:nil];
    [outlineView setColumnAutoresizingStyle:NSTableViewUniformColumnAutoresizingStyle];
    [outlineView setIndentationPerLevel:12.0];
    [outlineView setAllowsMultipleSelection:NO];
    [outlineView setAllowsEmptySelection:YES];
    [outlineView setFocusRingType:NSFocusRingTypeNone];
    [outlineView setDataSource:self];
    [outlineView setDelegate:self];
    [outlineView setTarget:self];
    [outlineView setAction:@selector(rowClicked:)];
    [outlineView setDoubleAction:@selector(rowDoubleClicked:)];

    [scrollView setDocumentView:outlineView];
    [outlineView release];   // scrollView が持つ
    return scrollView;
}

- (void)setDelegate:(id)aDelegate
{
    delegate = aDelegate;
}

- (NSArray *)headings
{
    return localHeadings;
}

- (void)addCollapsedPaths:(NSArray *)paths
{
    [collapsedPaths addObjectsFromArray:paths];
}

// 一覧の見出しのうち、今の本文の見出し（filePath が無いもの）だけを集め直す
- (void)updateLocalHeadings
{
    NSMutableArray *local = [NSMutableArray arrayWithCapacity:[headings count]];
    unsigned int i;
    for (i = 0; i < [headings count]; i++) {
        AWHeading *heading = [headings objectAtIndex:i];
        if ([heading filePath] == nil) {
            [local addObject:heading];
        }
    }
    [localHeadings release];
    localHeadings = [local retain];
}

- (void)setHeadings:(NSArray *)newHeadings
{
    // 見出しの並び（階層と文字）が前と同じなら、一覧は作り直さず位置だけ書き換える。
    // 本文を打っている間はほとんどこちらになるので速い。
    unsigned int count = [newHeadings count];
    if (headings != nil && [headings count] == count) {
        unsigned int i;
        BOOL same = YES;
        for (i = 0; i < count; i++) {
            if (![[headings objectAtIndex:i] isSameHeadingAs:[newHeadings objectAtIndex:i]]) {
                same = NO;
                break;
            }
        }
        if (same) {
            for (i = 0; i < count; i++) {
                // 型（AWHeading *）をはっきり書く。id のまま location を呼ぶと、
                // NSTextTab の location（小数）と取り違えられて値が壊れる
                AWHeading *oldHeading = [headings objectAtIndex:i];
                AWHeading *newHeading = [newHeadings objectAtIndex:i];
                [oldHeading setLocation:[newHeading location]];
            }
            [self updateLocalHeadings];
            return;
        }
    }

    NSArray *roots = [AWOutlineParser buildTreeFromHeadings:newHeadings];

    ignoreEvents = YES;
    // 古い見出しは一覧の再表示が終わるまで残しておく
    NSArray *oldHeadings = headings;
    NSArray *oldRoots = rootHeadings;
    headings = [newHeadings retain];
    rootHeadings = [roots retain];
    [self updateLocalHeadings];

    [outlineView reloadData];
    [self expandItemsIn:rootHeadings];

    [oldHeadings release];
    [oldRoots release];
    ignoreEvents = NO;
}

// 折りたたまれていなかった見出しを開く（作り直した一覧で、開閉の状態を元に戻す）
- (void)expandItemsIn:(NSArray *)items
{
    unsigned int count = [items count];
    unsigned int i;
    for (i = 0; i < count; i++) {
        AWHeading *item = [items objectAtIndex:i];
        if ([[item children] count] == 0) {
            continue;
        }
        if ([collapsedPaths containsObject:[item path]]) {
            continue;   // 閉じたままにする（中も開かない）
        }
        [outlineView expandItem:item];
        [self expandItemsIn:[item children]];
    }
}

- (void)selectHeadingAtLocation:(unsigned int)location
{
    NSArray *list = localHeadings;   // ほかの月の見出しは位置の意味が違うので使わない
    int index = [AWOutlineParser indexOfHeadingAtLocation:location inHeadings:list];
    int row = -1;

    if (index >= 0) {
        // 見出しが折りたたまれた章の中にあれば、見えている親を選ぶ
        AWHeading *item = [list objectAtIndex:index];
        row = [outlineView rowForItem:item];
        while (row < 0 && [item parent] != nil) {
            item = [item parent];
            row = [outlineView rowForItem:item];
        }
    }

    if (row == [outlineView selectedRow]) {
        return;   // 変わっていなければ何もしない
    }

    ignoreEvents = YES;
    if (row >= 0) {
        [outlineView selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
        [outlineView scrollRowToVisible:row];
    } else {
        [outlineView deselectAll:nil];
    }
    ignoreEvents = NO;
}

- (void)selectItemWithFilePath:(NSString *)path
{
    path = [path stringByStandardizingPath];
    unsigned int i;
    for (i = 0; i < [headings count]; i++) {
        AWHeading *item = [headings objectAtIndex:i];
        if ([[item filePath] length] == 0 || ![[[item filePath] stringByStandardizingPath] isEqualToString:path]) {
            continue;
        }
        int row = [outlineView rowForItem:item];
        if (row < 0) {
            // 年や月が閉じていれば、上から順に開く
            NSMutableArray *ancestors = [NSMutableArray array];
            AWHeading *parent = [item parent];
            while (parent != nil) {
                [ancestors insertObject:parent atIndex:0];
                parent = [parent parent];
            }
            unsigned int j;
            for (j = 0; j < [ancestors count]; j++) {
                [outlineView expandItem:[ancestors objectAtIndex:j]];
            }
            row = [outlineView rowForItem:item];
        }
        if (row >= 0 && row != [outlineView selectedRow]) {
            ignoreEvents = YES;
            [outlineView selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
            [outlineView scrollRowToVisible:row];
            ignoreEvents = NO;
        }
        return;
    }
}

- (void)detach
{
    [outlineView setDataSource:nil];
    [outlineView setDelegate:nil];
    [outlineView setTarget:nil];
    [NSObject cancelPreviousPerformRequestsWithTarget:self];   // 待っている名前の書き換えを取り消す
    delegate = nil;
}

#pragma mark クリック・選択

// 行をクリックしたとき（マウスを離したとき）
- (void)rowClicked:(id)sender
{
    int row = [outlineView clickedRow];
    if (row < 0) {
        return;
    }
    AWHeading *item = [outlineView itemAtRow:row];
    [delegate outlineController:self didChooseHeading:item focusText:YES];
}

// ダブルクリックしたとき：その見出しの名前を書き換えられるようにする
- (void)rowDoubleClicked:(id)sender
{
    int row = [outlineView clickedRow];
    if (row < 0) {
        return;
    }
    AWHeading *item = [outlineView itemAtRow:row];
    if ([item filePath] != nil) {
        return;   // ほかの月の見出しは、ここでは書き換えない
    }
    renaming = YES;
    [outlineView selectRow:row byExtendingSelection:NO];
    [outlineView editColumn:0 row:row withEvent:nil select:YES];
}

// 選択が変わったとき（矢印キーで動かしたときなど）
- (void)outlineViewSelectionDidChange:(NSNotification *)notification
{
    if (ignoreEvents) {
        return;
    }
    // マウスでクリックしたときは rowClicked: で処理するので、ここでは何もしない
    // （同じジャンプを 2 回しないため）
    NSEventType type = [[NSApp currentEvent] type];
    if (type == NSLeftMouseDown || type == NSLeftMouseUp || type == NSLeftMouseDragged) {
        return;
    }
    int row = [outlineView selectedRow];
    if (row < 0) {
        return;
    }
    [delegate outlineController:self didChooseHeading:[outlineView itemAtRow:row] focusText:NO];
}

// 開閉を覚えておく
- (void)outlineViewItemDidCollapse:(NSNotification *)notification
{
    if (ignoreEvents) {
        return;
    }
    AWHeading *item = [[notification userInfo] objectForKey:@"NSObject"];
    [collapsedPaths addObject:[item path]];
}

- (void)outlineViewItemDidExpand:(NSNotification *)notification
{
    if (ignoreEvents) {
        return;
    }
    AWHeading *item = [[notification userInfo] objectForKey:@"NSObject"];
    [collapsedPaths removeObject:[item path]];
}

#pragma mark 一覧に表示する中身（データソース）

- (int)outlineView:(NSOutlineView *)view numberOfChildrenOfItem:(id)item
{
    if (item == nil) {
        return [rootHeadings count];
    }
    return [[item children] count];
}

- (BOOL)outlineView:(NSOutlineView *)view isItemExpandable:(id)item
{
    return [[item children] count] > 0;
}

- (id)outlineView:(NSOutlineView *)view child:(int)index ofItem:(id)item
{
    if (item == nil) {
        return [rootHeadings objectAtIndex:index];
    }
    return [[item children] objectAtIndex:index];
}

- (id)outlineView:(NSOutlineView *)view objectValueForTableColumn:(NSTableColumn *)column byItem:(id)item
{
    NSString *title = [item title];
    if ([title length] == 0) {
        return AWStr("（無題）");
    }
    return title;
}

// ダブルクリックしたときだけ書き換えられる（1 回のクリックはジャンプ）
- (BOOL)outlineView:(NSOutlineView *)view shouldEditTableColumn:(NSTableColumn *)column item:(id)item
{
    return renaming;
}

// 名前の書き換えが終わった（Return を押した、ほかをクリックした）
- (void)outlineView:(NSOutlineView *)view setObjectValue:(id)object
     forTableColumn:(NSTableColumn *)column byItem:(id)item
{
    renaming = NO;
    if (![object isKindOfClass:[NSString class]]) {
        return;
    }
    // 一覧が書き換えを終えてから本文を書き換える（書き換えの途中で一覧を作り直さないため）
    NSDictionary *request = [NSDictionary dictionaryWithObjectsAndKeys:
                                item, @"heading", object, @"title", nil];
    [self performSelector:@selector(renameLater:) withObject:request afterDelay:0];
}

- (void)renameLater:(NSDictionary *)request
{
    AWHeading *heading = [request objectForKey:@"heading"];
    if ([headings indexOfObjectIdenticalTo:heading] == NSNotFound) {
        return;   // その間に一覧が作り直された
    }
    [delegate outlineController:self renameHeading:heading to:[request objectForKey:@"title"]];
}

- (void)controlTextDidEndEditing:(NSNotification *)notification
{
    renaming = NO;
}

// 第 1 階層（章）は太字にする
- (void)outlineView:(NSOutlineView *)view willDisplayCell:(id)cell
     forTableColumn:(NSTableColumn *)column item:(id)item
{
    if ([(AWHeading *)item level] == 1) {
        [cell setFont:[NSFont boldSystemFontOfSize:12.0]];
    } else {
        [cell setFont:[NSFont systemFontOfSize:12.0]];
    }
}

@end
