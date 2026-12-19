// AWOutlineController.m

#import "AWOutlineController.h"
#import "AWOutlineParser.h"
#import "AWHeading.h"
#import "AWHeadingNames.h"
#import "AWCommon.h"
#import "AWDocument.h"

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

// 夜の紙の色では、字が太って見えないように細く描く
- (void)drawRect:(NSRect)rect
{
    BOOL thin = AWBeginThinText();
    [super drawRect:rect];
    AWEndThinText(thin);
}

// 夜の紙の色では、選んだ行の帯を紺に合う色で塗る
// （そのままだと、ほかの欄を使っている間の帯が明るい灰色になり、生成りの文字が読めない）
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
@end

// 見出し一覧の 1 行の文字の部品。選んだ行は、この部品が自分でも帯を塗るので、
// 夜はその帯の色も紺に合う色にする（そのままだと明るい灰色の帯になり、生成りの文字が読めない）
@interface AWOutlineCell : NSTextFieldCell
@end
@implementation AWOutlineCell
- (NSColor *)highlightColorWithFrame:(NSRect)cellFrame inView:(NSView *)controlView
{
    if ([AWDocument isNightPaper]) {
        return [AWDocument selectionColor];
    }
    return [super highlightColorWithFrame:cellFrame inView:controlView];
}
@end

// 開閉の三角（▶ ▼）を、夜の紙の色で見える生成りで描いた絵。size は元の三角の絵の大きさ
static NSImage *AWNightTriangle(NSSize size, BOOL open)
{
    NSImage *image = [[[NSImage alloc] initWithSize:size] autorelease];
    [image lockFocus];
    NSBezierPath *path = [NSBezierPath bezierPath];
    float w = size.width, h = size.height;
    float s = MIN(w, h) * 0.62f;   // 三角の大きさ
    float cx = w / 2.0f, cy = h / 2.0f;
    if (open) {   // ▼（絵は y が上向き）
        [path moveToPoint:NSMakePoint(cx - s / 2.0f, cy + s * 0.35f)];
        [path lineToPoint:NSMakePoint(cx + s / 2.0f, cy + s * 0.35f)];
        [path lineToPoint:NSMakePoint(cx, cy - s * 0.45f)];
    } else {      // ▶
        [path moveToPoint:NSMakePoint(cx - s * 0.35f, cy + s / 2.0f)];
        [path lineToPoint:NSMakePoint(cx + s * 0.45f, cy)];
        [path lineToPoint:NSMakePoint(cx - s * 0.35f, cy - s / 2.0f)];
    }
    [path closePath];
    [[NSColor colorWithCalibratedRed:0.80 green:0.78 blue:0.70 alpha:1.0] set];
    [path fill];
    [image unlockFocus];
    return image;
}

@implementation AWOutlineController

- (id)init
{
    self = [super init];
    if (self != nil) {
        collapsedPaths = [[NSMutableSet alloc] init];
        names = [[AWHeadingNames alloc] init];
    }
    return self;
}

- (void)dealloc
{
    [headings release];
    [localHeadings release];
    [rootHeadings release];
    [collapsedPaths release];
    [names release];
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
    AWOutlineCell *cell = [[[AWOutlineCell alloc] initTextCell:@""] autorelease];
    [cell setEditable:YES];
    [column setDataCell:cell];
    [cell setFont:[NSFont systemFontOfSize:[AWDocument paneFontSize]]];
    [cell setLineBreakMode:NSLineBreakByTruncatingTail];   // 長い見出しは末尾を「…」に
    [outlineView addTableColumn:column];
    [outlineView setOutlineTableColumn:column];
    [column release];

    [outlineView setHeaderView:nil];
    [outlineView setColumnAutoresizingStyle:NSTableViewUniformColumnAutoresizingStyle];
    [outlineView setIndentationPerLevel:12.0];
    // 字下げに合わせて列の幅を勝手に広げさせない（広がると欄からはみ出し、長い見出しの「…」も見えなかった。2026-12-20）
    [outlineView setAutoresizesOutlineColumn:NO];
    AWUsePlainTableStyle(outlineView);
    [outlineView setAllowsMultipleSelection:NO];
    [outlineView setAllowsEmptySelection:YES];
    [outlineView setFocusRingType:NSFocusRingTypeNone];
    [outlineView setBackgroundColor:[AWDocument outlineBackgroundColor]];
    [outlineView setDataSource:(id)self];
    [outlineView setDelegate:(id)self];
    [outlineView setTarget:self];
    [outlineView setAction:@selector(rowClicked:)];
    [outlineView setDoubleAction:@selector(rowDoubleClicked:)];

    [scrollView setDocumentView:outlineView];
    [scrollView setBackgroundColor:[AWDocument outlineBackgroundColor]];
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

- (void)loadHeadingNames:(NSArray *)entries
{
    [names setEntries:entries];
}

- (NSArray *)headingNameEntries
{
    return [names entriesForHeadings:localHeadings];
}

- (void)setShortName:(NSString *)name ofHeading:(AWHeading *)heading
{
    [heading setShortName:name];
    [outlineView setNeedsDisplay:YES];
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
            if ([names isFresh]) {
                // 「保存した状態に戻す」など、見出しは同じで名前だけ読み直した
                [names applyToHeadings:localHeadings from:nil];
                [outlineView setNeedsDisplay:YES];
            }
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
    NSArray *oldLocal = [[localHeadings retain] autorelease];
    [self updateLocalHeadings];
    [names applyToHeadings:localHeadings from:oldLocal];   // 短い名前を新しい見出しに引き継ぐ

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
        if ([[(AWHeading *)item children] count] == 0) {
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

- (NSInteger)outlineView:(NSOutlineView *)view numberOfChildrenOfItem:(id)item
{
    if (item == nil) {
        return [rootHeadings count];
    }
    return [[(AWHeading *)item children] count];
}

- (BOOL)outlineView:(NSOutlineView *)view isItemExpandable:(id)item
{
    return [[(AWHeading *)item children] count] > 0;
}

- (id)outlineView:(NSOutlineView *)view child:(NSInteger)index ofItem:(id)item
{
    if (item == nil) {
        return [rootHeadings objectAtIndex:index];
    }
    return [[(AWHeading *)item children] objectAtIndex:index];
}

- (id)outlineView:(NSOutlineView *)view objectValueForTableColumn:(NSTableColumn *)column byItem:(id)item
{
    NSString *title = [(AWHeading *)item displayName];
    if ([title length] == 0) {
        return AWStr("（無題）");
    }
    return title;
}

// 長くて「…」で切れている見出しと、短い名前を付けた見出しは、マウスを置くと本文の見出しの全文を出す（2026-12-20。10.4 から使える仕組み）
- (NSString *)outlineView:(NSOutlineView *)view toolTipForCell:(NSCell *)cell rect:(NSRectPointer)rect
              tableColumn:(NSTableColumn *)column item:(id)item mouseLocation:(NSPoint)mouseLocation
{
    NSString *title = [(AWHeading *)item title];
    if ([(AWHeading *)item shortName] != nil) {
        return title;
    }
    float size = [AWDocument paneFontSize];   // 描くときと同じフォント（第 1 階層は太字）
    NSFont *font = ([(AWHeading *)item level] == 1) ? [NSFont boldSystemFontOfSize:size] : [NSFont systemFontOfSize:size];
    return AWTitleIsCut(title, font, rect->size.width) ? title : nil;
}

// 10.6 以降が自動で出す「切れた字の続き」は使わない（上の全文と二重に出さないため）
- (BOOL)outlineView:(NSOutlineView *)view shouldShowCellExpansionForTableColumn:(NSTableColumn *)column item:(id)item
{
    return NO;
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
    // 一覧が書き換えを終えてから名前を付ける（書き換えの途中で一覧を作り直さないため）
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

// 第 1 階層（章）は太字にする。文字の色は紙の色に合わせる（夜は生成り）
- (void)outlineView:(NSOutlineView *)view willDisplayCell:(id)cell
     forTableColumn:(NSTableColumn *)column item:(id)item
{
    float size = [AWDocument paneFontSize];   // 環境設定の「一覧の文字」
    if ([(AWHeading *)item level] == 1) {
        [cell setFont:[NSFont boldSystemFontOfSize:size]];
    } else {
        [cell setFont:[NSFont systemFontOfSize:size]];
    }
    if ([cell respondsToSelector:@selector(setTextColor:)]) {
        [(NSTextFieldCell *)cell setTextColor:[AWDocument paneTextColor]];
    }
}

// 開閉の三角。夜は生成りの三角に替え、ふだんは元の絵に戻す
- (void)outlineView:(NSOutlineView *)view willDisplayOutlineCell:(id)cell
     forTableColumn:(NSTableColumn *)column item:(id)item
{
    static NSImage *dayClosed = nil, *dayOpen = nil, *nightClosed = nil, *nightOpen = nil;
    if (![cell isKindOfClass:[NSButtonCell class]]) {
        return;
    }
    NSButtonCell *button = (NSButtonCell *)cell;
    if (dayClosed == nil && [button image] != nil) {
        // 最初に元の絵を覚えておく（ふだんの色に戻すとき使う）
        dayClosed = [[button image] retain];
        dayOpen = [[button alternateImage] retain];
        nightClosed = [AWNightTriangle([dayClosed size], NO) retain];
        nightOpen = [AWNightTriangle([dayClosed size], YES) retain];
    }
    if (dayClosed == nil) {
        return;
    }
    if ([AWDocument isNightPaper]) {
        [button setImage:nightClosed];
        [button setAlternateImage:nightOpen];
    } else {
        [button setImage:dayClosed];
        [button setAlternateImage:dayOpen];
    }
}

- (void)applyAppearance
{
    [outlineView setBackgroundColor:[AWDocument outlineBackgroundColor]];
    [[outlineView enclosingScrollView] setBackgroundColor:[AWDocument outlineBackgroundColor]];   // 行の無い下の部分も
    // 行の高さを字の大きさに合わせる（12 ポイントで 17。Tiger のいつもの高さ）
    float height = [AWDocument paneFontSize] + 5.0f;
    if (fabs([outlineView rowHeight] - height) > 0.1) {
        [outlineView setRowHeight:height];
    }
    [outlineView setNeedsDisplay:YES];
}

@end
