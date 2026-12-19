// AWCardController.m

#import "AWCardController.h"
#import "AWCardView.h"
#import "AWCard.h"
#import "AWHeading.h"
#import "AWCardStore.h"
#import "AWCardLinker.h"
#import "AWDocument.h"
#import "AWCommon.h"
#import "AWPaneHeader.h"

#define AW_LIST_MARGIN   8.0    // カード欄の左右と上のすき間
#define AW_ROW_GAP       6.0    // カードどうしのすき間
#define AW_SAVE_DELAY    1.0    // 文字を打つのが止まってから保存するまで（秒）
#define AW_RETIRE_DELAY  1.0    // 外したカードを消すまでの待ち時間（秒）
#define AW_ANCHOR_SHOWN  10     // 結びつき先の表示に出す文章の長さ（字）

// カードを上から並べるための面（y=0 が上）。つまんでいるカードの下にだけ影を描く
@interface AWCardListView : NSView
{
    NSRect liftedRect;   // つまんでいるカードの場所（つまんでいなければ空）
}
- (void)setLiftedRect:(NSRect)rect;
@end

@implementation AWCardListView

// メタル調のウインドウでも、ここをつまんだときにウインドウが動かないようにする
- (BOOL)mouseDownCanMoveWindow
{
    return NO;
}
- (BOOL)isFlipped
{
    return YES;
}
- (void)setLiftedRect:(NSRect)rect
{
    [self setNeedsDisplayInRect:NSInsetRect(liftedRect, -14, -14)];
    liftedRect = rect;
    [self setNeedsDisplayInRect:NSInsetRect(liftedRect, -14, -14)];
}
- (void)drawRect:(NSRect)rect
{
    [[AWDocument cardPaneColor] set];
    NSRectFill(rect);
    if (!NSIsEmptyRect(liftedRect)) {
        // 持ち上げた感じの影（NSShadow は 10.3 から）。ふだんは描かないので軽い
        [NSGraphicsContext saveGraphicsState];
        NSShadow *shadow = [[[NSShadow alloc] init] autorelease];
        [shadow setShadowOffset:NSMakeSize(3, -5)];   // 右下へ（この面は上下が逆なので -5 で下）
        [shadow setShadowBlurRadius:8];
        [shadow setShadowColor:[NSColor colorWithCalibratedWhite:0.0 alpha:0.45]];
        [shadow set];
        [[AWDocument cardPaneColor] set];
        [[NSBezierPath bezierPathWithRect:NSInsetRect(liftedRect, 2, 2)] fill];
        [NSGraphicsContext restoreGraphicsState];
    }
}
@end

@interface AWCardController (Private)
- (void)paneFrameDidChange:(NSNotification *)notification;
- (void)cardsDidReload:(NSNotification *)notification;
- (void)layoutPaneControls;
- (void)rebuildList;
- (void)releaseRetiredViews;
- (void)layoutList;
- (void)updateTitle;
- (void)updateLinkOfCardView:(AWCardView *)cardView;
- (void)addCard:(id)sender;
- (BOOL)linkCard:(AWCard *)card;
- (void)focusCard:(AWCard *)card;
- (void)scheduleSave;
- (void)saveNow;
- (void)deleteCard:(AWCard *)card;
- (void)layoutListLater;
- (void)jumpForCardView:(AWCardView *)cardView quietly:(BOOL)quietly;
@end

@implementation AWCardController

- (id)init
{
    self = [super init];
    if (self != nil) {
        cardViews = [[NSMutableArray alloc] init];
        retiredViews = [[NSMutableArray alloc] init];
        undoManager = [[NSUndoManager alloc] init];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [cardViews release];
    [retiredViews release];
    [undoManager release];
    [super dealloc];
}

#pragma mark 画面の組み立て

- (NSView *)makeCardPaneWithFrame:(NSRect)frame
{
    pane = [[[NSView alloc] initWithFrame:frame] autorelease];

    // 上の帯：題名と「追加＋」（カードを足す）。欄の出し入れは下の欄の「カード」ボタンで行う
    header = [[AWPaneHeader alloc] initWithFrame:NSMakeRect(0, 0, frame.size.width, AW_PANE_HEADER_HEIGHT)
                                           title:AWStr("カード")];
    [header addButtonWithTitle:AWStr("追加＋")
                        target:self
                        action:@selector(addCard:)
                       toolTip:AWStr("カードを追加する（本文で文章を選んでいれば、その文章に結びつける）")];
    [pane addSubview:header];
    [header release];   // pane が持つ

    scrollView = [[NSScrollView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)];
    [scrollView setHasVerticalScroller:YES];
    [scrollView setHasHorizontalScroller:NO];
    [scrollView setAutohidesScrollers:YES];
    [scrollView setBorderType:NSNoBorder];
    [scrollView setBackgroundColor:[AWDocument cardPaneColor]];
    listView = [[AWCardListView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)];
    [scrollView setDocumentView:listView];
    [listView release];
    [pane addSubview:scrollView];
    [scrollView release];

    // カード欄の大きさが変わったら（仕切りのドラッグなど）並べ直す
    [pane setPostsFrameChangedNotifications:YES];
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:self
               selector:@selector(paneFrameDidChange:)
                   name:NSViewFrameDidChangeNotification
                 object:pane];

    [self layoutPaneControls];
    return pane;
}

- (void)setDocument:(AWDocument *)aDocument
{
    document = aDocument;
    // 「保存した状態に戻す」などでカードが読み直されたら、表示を作り直す
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:self
               selector:@selector(cardsDidReload:)
                   name:AWCardsDidReloadNotification
                 object:document];
    [self rebuildList];
}

- (void)setDelegate:(id)aDelegate
{
    delegate = aDelegate;
}

- (void)detach
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    document = nil;
    delegate = nil;
}

- (void)paneFrameDidChange:(NSNotification *)notification
{
    [self layoutPaneControls];
    [self layoutList];
}

- (void)cardsDidReload:(NSNotification *)notification
{
    [self rebuildList];
}

// 上の帯とカードの一覧の位置を決める
- (void)layoutPaneControls
{
    NSRect bounds = [pane bounds];
    float w = bounds.size.width;
    float h = bounds.size.height;

    [header setFrame:NSMakeRect(0, h - AW_PANE_HEADER_HEIGHT, w, AW_PANE_HEADER_HEIGHT)];
    [scrollView setFrame:NSMakeRect(0, 0, w, MAX(0, h - AW_PANE_HEADER_HEIGHT))];
}

- (void)updateTitle
{
    unsigned int count = [[document cardStore] count];
    [header setTitle:[NSString stringWithFormat:AWStr("カード（%u 枚）"), count]];
}

#pragma mark 一覧の作り直し

- (void)rebuildList
{
    unsigned int i;

    // カードの文字欄に入力中なら、先に入力先を外す。
    // 外さずにカードを消すと、消えたカードにキー入力が届いてアプリが落ちる。
    NSWindow *window = [pane window];
    NSResponder *first = [window firstResponder];
    if ([first isKindOfClass:[NSView class]] && [(NSView *)first isDescendantOf:listView]) {
        // 変換中（未確定）の文字があれば確定させる。そのままだと入力先を外したときに消えてしまう
        if ([first isKindOfClass:[NSTextView class]] && [(NSTextView *)first hasMarkedText]) {
            NSTextView *editing = (NSTextView *)first;
            [editing unmarkText];
            [[NSInputManager currentInputManager] markedTextAbandoned:editing];
        }
        [window makeFirstResponder:nil];
    }

    // 外したカードはすぐには消さず、1 秒ほど残しておく。
    // 日本語入力（ことえり）は入力先の文字欄をしばらく覚えているので、
    // すぐ消すと、次のキー入力で消えた文字欄を呼び出してアプリが落ちる。
    [retiredViews addObjectsFromArray:cardViews];
    for (i = 0; i < [cardViews count]; i++) {
        NSView *view = [cardViews objectAtIndex:i];
        [view removeFromSuperview];
    }
    [cardViews removeAllObjects];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(releaseRetiredViews) object:nil];
    [self performSelector:@selector(releaseRetiredViews) withObject:nil afterDelay:AW_RETIRE_DELAY];
    [undoManager removeAllActions];

    NSArray *cards = [[document cardStore] sortedCards];
    for (i = 0; i < [cards count]; i++) {
        AWCardView *view = [[AWCardView alloc] initWithCard:[cards objectAtIndex:i] delegate:self];
        [cardViews addObject:view];
        [listView addSubview:view];
        [self updateLinkOfCardView:view];
        [view release];
    }

    for (i = 0; i < [cardViews count]; i++) {
        [(AWCardView *)[cardViews objectAtIndex:i] updateMoveButtons];
    }
    [self updateTitle];
    [self layoutList];
}

- (void)releaseRetiredViews
{
    [retiredViews removeAllObjects];
}

// 紙の色（夜かどうか）が変わったら呼ぶ。欄の地・カードの色・結びつき先の文字の色を付け直す
- (void)applyAppearance
{
    [scrollView setBackgroundColor:[AWDocument cardPaneColor]];
    [listView setNeedsDisplay:YES];
    unsigned int i;
    for (i = 0; i < [cardViews count]; i++) {
        [(AWCardView *)[cardViews objectAtIndex:i] applyAppearance];
    }
    [self layoutList];   // 字の大きさが変わると、カードの高さも変わる
    [self refreshLinks];
}

// カードを上から順に並べる（カードの高さは中の文字の量で変わる）
- (void)layoutList
{
    NSRect clip = [[scrollView contentView] bounds];
    float width = clip.size.width;
    float inner = width - AW_LIST_MARGIN * 2;
    float y = AW_LIST_MARGIN;
    unsigned int i;

    for (i = 0; i < [cardViews count]; i++) {
        AWCardView *view = [cardViews objectAtIndex:i];
        float h = [view layoutForWidth:inner];
        [view setFrameOrigin:NSMakePoint(AW_LIST_MARGIN, y)];
        y += h + AW_ROW_GAP;
    }

    [listView setFrameSize:NSMakeSize(width, MAX(y + AW_LIST_MARGIN, clip.size.height))];
    [listView setNeedsDisplay:YES];
}

#pragma mark 結びつき先の表示

// カードの結びつき先を探して、カードの下の行に表示する
- (void)updateLinkOfCardView:(AWCardView *)cardView
{
    AWCard *card = [cardView card];
    NSString *text = [delegate cardControllerText:self];
    NSArray *headings = [delegate cardControllerHeadings:self];
    if (text == nil || headings == nil) {
        return;
    }

    NSRange range;
    AWLinkStatus status = [AWCardLinker resolveCard:card inText:text headings:headings range:&range];

    // 見出しの名前（経路の最後の部分）
    NSString *title = [[[card headingPath] componentsSeparatedByString:@"/"] lastObject];
    int headingNumber = [AWCardLinker indexOfHeadingWithPath:[card headingPath] index:[card headingIndex] inHeadings:headings];
    if (headingNumber >= 0) {
        title = [[headings objectAtIndex:headingNumber] displayName];   // 短い名前があれば、一覧と同じ名前で出す
    }
    if ([title length] == 0) {
        title = AWStr("本文");
    }
    NSString *anchor = [card anchor];
    if ([anchor length] > AW_ANCHOR_SHOWN) {
        anchor = [[anchor substringToIndex:AW_ANCHOR_SHOWN] stringByAppendingString:AWStr("…")];
    }

    NSColor *blue = [NSColor colorWithCalibratedRed:0.10 green:0.30 blue:0.80 alpha:1.0];
    NSColor *orange = [NSColor colorWithCalibratedRed:0.85 green:0.45 blue:0.00 alpha:1.0];
    NSColor *red = [NSColor colorWithCalibratedRed:0.80 green:0.10 blue:0.10 alpha:1.0];
    NSColor *gray = [NSColor grayColor];
    if ([AWDocument isNightPaper]) {
        // 夜は紺の地で読めるよう、明るめの色にする
        blue = [NSColor colorWithCalibratedRed:0.62 green:0.78 blue:1.00 alpha:1.0];
        orange = [NSColor colorWithCalibratedRed:1.00 green:0.70 blue:0.35 alpha:1.0];
        red = [NSColor colorWithCalibratedRed:1.00 green:0.50 blue:0.50 alpha:1.0];
        gray = [NSColor colorWithCalibratedRed:0.74 green:0.76 blue:0.82 alpha:1.0];
    }

    switch (status) {
    case AWLinkFound:
        [cardView setLinkText:[NSString stringWithFormat:AWStr("→ %@「%@」"), title, anchor]
                        color:blue clickable:YES];
        break;
    case AWLinkHeading:
        [cardView setLinkText:[NSString stringWithFormat:AWStr("→ %@"), title]
                        color:blue clickable:YES];
        break;
    case AWLinkMoved:
        [cardView setLinkText:[NSString stringWithFormat:AWStr("※ %@（文章が変わっています）"), title]
                        color:orange clickable:YES];
        break;
    case AWLinkBroken:
        [cardView setLinkText:AWStr("※ リンク切れ（見出しも文章も見つかりません）")
                        color:red clickable:NO];
        break;
    default:
        // 結びつきの無いカードは、思いつきを書き出したメモとしてふつうの状態なので、何も書かない
        // （前は薄い灰色で「本文と結びついていません」と出していたが、使えないカードのように見えた。2026-12-18）
        [cardView setLinkText:@"" color:gray clickable:NO];
        break;
    }
}

- (void)refreshLinks
{
    unsigned int i;
    for (i = 0; i < [cardViews count]; i++) {
        [self updateLinkOfCardView:[cardViews objectAtIndex:i]];
    }
}

- (void)remapLinksFromHeadings:(NSArray *)oldHeadings toHeadings:(NSArray *)newHeadings
{
    unsigned int count = [oldHeadings count];
    if (count == 0 || count != [newHeadings count]) {
        return;   // 見出しが増えた・減ったときは、取り違えないように何もしない
    }
    // 変わった見出しだけを「古い経路と番号 → 新しい見出し」の表にする
    NSMutableDictionary *changes = [NSMutableDictionary dictionary];
    unsigned int i;
    for (i = 0; i < count; i++) {
        AWHeading *before = [oldHeadings objectAtIndex:i];   // 型をはっきり書く
        AWHeading *after = [newHeadings objectAtIndex:i];
        if ([before level] != [after level]) {
            return;   // 階層の並びが違う：別の見出しに入れ替わった可能性があるので何もしない
        }
        if (![[before path] isEqualToString:[after path]] || [before pathIndex] != [after pathIndex]) {
            NSString *key = [NSString stringWithFormat:@"%d\t%@", [before pathIndex], [before path]];
            [changes setObject:after forKey:key];
        }
    }
    if ([changes count] == 0) {
        return;
    }
    // 1 回でまとめて付け替える（順番に付け替えると、入れ替わった見出しどうしで取り違えるため）
    NSArray *cards = [[document cardStore] sortedCards];
    BOOL changed = NO;
    for (i = 0; i < [cards count]; i++) {
        AWCard *card = [cards objectAtIndex:i];
        if ([[card headingPath] length] == 0) {
            continue;
        }
        NSString *key = [NSString stringWithFormat:@"%d\t%@", [card headingIndex], [card headingPath]];
        AWHeading *after = [changes objectForKey:key];
        if (after != nil) {
            [card setLinkWithHeadingPath:[after path] headingIndex:[after pathIndex]
                                  anchor:[card anchor] offset:[card offset]];
            changed = YES;
        }
    }
    if (changed) {
        [self saveNow];
        [self refreshLinks];
    }
}

#pragma mark カードの追加・結びつけ・移動

- (void)addCard:(id)sender
{
    AWCardStore *store = [document cardStore];
    if (store == nil) {
        return;
    }
    AWCard *card = [AWCard card];
    [card setOrder:[store nextOrder]];

    // 本文で文章を選んでいれば、その文章に結びつける
    NSRange selection = [delegate cardControllerSelection:self];
    if (selection.length > 0) {
        [self linkCard:card];
    }

    [store addCard:card];
    [self saveNow];
    [self rebuildList];
    [self focusCard:card];
}

// 本文の選択範囲（またはカーソルのある見出し）にカードを結びつける
- (BOOL)linkCard:(AWCard *)card
{
    NSString *text = [delegate cardControllerText:self];
    NSArray *headings = [delegate cardControllerHeadings:self];
    NSRange selection = [delegate cardControllerSelection:self];
    return [AWCardLinker linkCard:card selection:selection inText:text headings:headings];
}

// カードの文字欄に入力を移し、見える位置までスクロールする
- (void)focusCard:(AWCard *)card
{
    unsigned int i;
    for (i = 0; i < [cardViews count]; i++) {
        AWCardView *cardView = [cardViews objectAtIndex:i];
        if ([cardView card] == card) {
            [[pane window] makeFirstResponder:[cardView textView]];
            [listView scrollRectToVisible:[cardView frame]];
            return;
        }
    }
}

#pragma mark カードからの知らせ（AWCardView の delegate）

- (void)cardViewTextDidChange:(AWCardView *)cardView
{
    [self layoutList];   // 文字が増えて行が増えたらカードを高くする
    NSTextView *textView = [cardView textView];
    [textView scrollRangeToVisible:[textView selectedRange]];
    [self scheduleSave];
}

- (void)cardViewDoneDidChange:(AWCardView *)cardView
{
    [self saveNow];
}

- (void)cardViewWantsLink:(AWCardView *)cardView
{
    if (![self linkCard:[cardView card]]) {
        NSBeginAlertSheet(AWStr("結びつける場所がありません"),
                          @"OK", nil, nil, [pane window], nil, NULL, NULL, NULL,
                          @"%@", AWStr("本文で文章を選ぶか、見出しの下にカーソルを置いてから「リンク」を押してください。"));
        return;
    }
    [self updateLinkOfCardView:cardView];
    [self saveNow];
}

- (void)cardViewWantsUnlink:(AWCardView *)cardView
{
    [[cardView card] removeLink];
    [self updateLinkOfCardView:cardView];
    [self saveNow];
}

- (void)cardViewWantsJump:(AWCardView *)cardView
{
    [self jumpForCardView:cardView quietly:NO];
}

// カードの文字をクリックした：結びつき先があれば本文をそこへ動かす（入力はカードのまま。無ければ何もしない）
- (void)cardViewWantsQuietJump:(AWCardView *)cardView
{
    [self jumpForCardView:cardView quietly:YES];
}

// quietly が YES なら、結びつき先が無くても音を鳴らさず、入力も本文へ移さない
- (void)jumpForCardView:(AWCardView *)cardView quietly:(BOOL)quietly
{
    NSString *text = [delegate cardControllerText:self];
    NSArray *headings = [delegate cardControllerHeadings:self];
    NSRange range;
    AWLinkStatus status = [AWCardLinker resolveCard:[cardView card] inText:text headings:headings range:&range];
    [self updateLinkOfCardView:cardView];
    if (status == AWLinkNone || status == AWLinkBroken) {
        if (!quietly) {
            NSBeep();
        }
        return;
    }
    if (quietly) {
        [delegate cardController:self showRange:range];
    } else {
        [delegate cardController:self jumpToRange:range];
    }
}

- (void)cardViewWantsDelete:(AWCardView *)cardView
{
    AWCard *card = [cardView card];
    if ([[card text] length] == 0) {
        [self deleteCard:card];   // 空のカードは確かめずに消す
        return;
    }
    NSAlert *alert = [[[NSAlert alloc] init] autorelease];
    [alert setMessageText:AWStr("このカードを削除しますか？")];
    [alert setInformativeText:AWStr("削除したカードは元に戻せません。")];
    [alert addButtonWithTitle:AWStr("削除")];
    [alert addButtonWithTitle:AWStr("キャンセル")];
    [alert beginSheetModalForWindow:[pane window]
                      modalDelegate:self
                     didEndSelector:@selector(deleteAlertDidEnd:returnCode:contextInfo:)
                        contextInfo:[card retain]];   // 終わったら release する
}

- (void)deleteAlertDidEnd:(NSAlert *)alert returnCode:(int)returnCode contextInfo:(void *)contextInfo
{
    AWCard *card = (AWCard *)contextInfo;
    if (returnCode == NSAlertFirstButtonReturn) {
        [self deleteCard:card];
    }
    [card release];
}

- (void)deleteCard:(AWCard *)card
{
    [[document cardStore] removeCard:card];
    [self saveNow];
    [self rebuildList];
}

- (BOOL)cardView:(AWCardView *)cardView canMoveBy:(int)delta
{
    int index = (int)[cardViews indexOfObjectIdenticalTo:cardView];
    int target = index + delta;
    return index >= 0 && target >= 0 && target < (int)[cardViews count];
}

// カードを 1 つ上（delta = -1）か 1 つ下（+1）へ動かす。隣のカードと並び順（order）を入れ替える
- (void)cardView:(AWCardView *)cardView wantsMoveBy:(int)delta
{
    if (![self cardView:cardView canMoveBy:delta]) {
        NSBeep();
        return;
    }
    int index = (int)[cardViews indexOfObjectIdenticalTo:cardView];
    AWCard *card = [cardView card];
    AWCard *other = [(AWCardView *)[cardViews objectAtIndex:index + delta] card];
    int order = [card order];
    [card setOrder:[other order]];
    [other setOrder:order];
    if ([card order] == [other order]) {
        // 古いファイルなどで同じ番号だったときは、ずらして順番をはっきりさせる
        [card setOrder:[other order] + delta];
    }
    [self saveNow];
    [self rebuildList];
    // 動かしたカードが見えるようにする
    unsigned int i;
    for (i = 0; i < [cardViews count]; i++) {
        AWCardView *view = [cardViews objectAtIndex:i];
        if ([view card] == card) {
            [listView scrollRectToVisible:[view frame]];
            break;
        }
    }
}

// カードの縁をつまんで上下に動かす。
// マウスを離すまで、ここでマウスの動きを追いかける（Tiger からある「追いかけるループ」の書き方）
- (void)cardView:(AWCardView *)cardView dragWithEvent:(NSEvent *)event
{
    NSWindow *window = [pane window];
    NSPoint start = [listView convertPoint:[event locationInWindow] fromView:nil];
    NSRect original = [cardView frame];
    BOOL dragging = NO;

    while (YES) {
        NSEvent *next = [window nextEventMatchingMask:(NSLeftMouseDraggedMask | NSLeftMouseUpMask)];
        NSPoint point = [listView convertPoint:[next locationInWindow] fromView:nil];
        if ([next type] == NSLeftMouseUp) {
            break;
        }
        float dy = point.y - start.y;
        if (!dragging) {
            if (fabsf(dy) < 4.0f) {
                continue;   // 少し動いただけならまだ始めない（ただのクリックと区別するため）
            }
            dragging = YES;
            [[NSCursor closedHandCursor] push];   // つまんでいる手のひら
            // いちばん手前に描かれるよう、付け直す
            [cardView retain];
            [cardView removeFromSuperview];
            [listView addSubview:cardView];
            [cardView release];
        }
        NSRect frame = original;
        frame.origin.y = original.origin.y + dy;
        [cardView setFrame:frame];
        [(AWCardListView *)listView setLiftedRect:frame];   // カードの下に影
        [listView autoscroll:next];   // 欄の上や下の端まで行ったら、欄を送る
        [listView setNeedsDisplay:YES];
    }
    if (!dragging) {
        // ただのクリック：カードのどこを押しても、本文の結びつき先へ飛ぶ（結びつきの無いカードなら何もしない）
        [self jumpForCardView:cardView quietly:YES];
        return;
    }
    [NSCursor pop];
    [(AWCardListView *)listView setLiftedRect:NSZeroRect];   // 影を消す

    // 離したところ（カードの真ん中の高さ）より上にあるカードの数が、新しい順番
    float middle = NSMidY([cardView frame]);
    unsigned int newIndex = 0;
    unsigned int i;
    for (i = 0; i < [cardViews count]; i++) {
        AWCardView *view = [cardViews objectAtIndex:i];
        if (view != cardView && NSMidY([view frame]) < middle) {
            newIndex++;
        }
    }
    // 並び順を 0, 1, 2… に振り直す
    NSMutableArray *cards = [NSMutableArray arrayWithArray:[[document cardStore] sortedCards]];
    AWCard *card = [cardView card];
    [cards removeObjectIdenticalTo:card];
    [cards insertObject:card atIndex:MIN(newIndex, [cards count])];
    for (i = 0; i < [cards count]; i++) {
        [(AWCard *)[cards objectAtIndex:i] setOrder:(int)i];
    }
    [self saveNow];
    [self rebuildList];
}

// 変換中に文字が増えた・減った：文字の処理が終わってから、カードの高さを計り直す
//（処理の途中で計り直すと、文字の並べ方の計算と重なって危ないので、ひと呼吸おく）
- (void)cardViewNeedsLayout:(AWCardView *)cardView
{
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(layoutListLater) object:nil];
    [self performSelector:@selector(layoutListLater) withObject:nil afterDelay:0];
}

- (void)layoutListLater
{
    [self layoutList];
    // 入力中のカードの、カーソルのあたりが見えるようにする
    NSResponder *first = [[pane window] firstResponder];
    if ([first isKindOfClass:[NSTextView class]] && [(NSView *)first isDescendantOf:listView]) {
        NSTextView *editing = (NSTextView *)first;
        [editing scrollRangeToVisible:[editing selectedRange]];
    }
}

- (void)cardViewColorDidChange:(AWCardView *)cardView
{
    [self saveNow];
}

- (NSUndoManager *)cardUndoManager
{
    return undoManager;
}

#pragma mark 保存

// 文字を打っている間は保存を待ち、止まってから保存する
- (void)scheduleSave
{
    savePending = YES;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(saveNow) object:nil];
    [self performSelector:@selector(saveNow) withObject:nil afterDelay:AW_SAVE_DELAY];
}

- (void)saveNow
{
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(saveNow) object:nil];
    savePending = NO;
    [document cardsDidChange];
    [self updateTitle];
    [delegate cardControllerDidChangeCards:self];
}

- (void)flushPendingSave
{
    if (savePending) {
        [self saveNow];
    }
}

@end
