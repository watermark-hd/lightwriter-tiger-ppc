// AWFocusWindow.m

#import "AWFocusWindow.h"
#import "AWCommon.h"
#import <Carbon/Carbon.h>               // SetSystemUIMode（メニューバーを隠す）
#import <IOKit/ps/IOPowerSources.h>     // 電池の残り
#import <IOKit/ps/IOPSKeys.h>

#define AW_KEY_ESCAPE 53   // Esc キーの番号

@implementation AWFocusWindow

- (id)initWithScreen:(NSScreen *)screen
{
    self = [super initWithContentRect:[screen frame]
                            styleMask:NSBorderlessWindowMask
                              backing:NSBackingStoreBuffered
                                defer:NO];
    if (self != nil) {
        [self setReleasedWhenClosed:NO];
        [self setHasShadow:NO];
        [self setAcceptsMouseMovedEvents:NO];
    }
    return self;
}

// 縁のないウインドウは、ふつうはキー入力を受け取れない。受け取れるようにする
- (BOOL)canBecomeKeyWindow
{
    return YES;
}

// 「メイン」のウインドウにもなる。
// メインにならないと、環境設定を閉じたときなどに Mac OS X が後ろの元のウインドウ（メイン）を前に出してしまい、
// 画面がちらつく（2026-12-04）。メインになる代わりに、保存などの書類あての命令は下で書類に届ける
- (BOOL)canBecomeMainWindow
{
    return YES;
}

#pragma mark 書類あての命令を、元のウインドウの書類に届ける

// このウインドウの持ち主（AWWindowController）の書類
- (NSDocument *)ownerDocument
{
    id owner = [self delegate];
    if ([owner respondsToSelector:@selector(document)]) {
        return [owner document];
    }
    return nil;
}

- (IBAction)saveDocument:(id)sender
{
    [[self ownerDocument] saveDocument:sender];
}

- (IBAction)saveDocumentAs:(id)sender
{
    [[self ownerDocument] saveDocumentAs:sender];
}

- (IBAction)saveDocumentTo:(id)sender
{
    [[self ownerDocument] saveDocumentTo:sender];
}

- (IBAction)revertDocumentToSaved:(id)sender
{
    [[self ownerDocument] revertDocumentToSaved:sender];
}

- (IBAction)printDocument:(id)sender
{
    [[self ownerDocument] printDocument:sender];
}

- (IBAction)runPageLayout:(id)sender
{
    [[self ownerDocument] runPageLayout:sender];
}

// メニューの項目を使えるかどうかも、書類に聞く
- (BOOL)validateMenuItem:(NSMenuItem *)item
{
    SEL action = [item action];
    if (action == @selector(saveDocument:) || action == @selector(saveDocumentAs:)
        || action == @selector(saveDocumentTo:) || action == @selector(revertDocumentToSaved:)
        || action == @selector(printDocument:) || action == @selector(runPageLayout:)) {
        NSDocument *document = [self ownerDocument];
        return (document != nil) && [document validateMenuItem:item];
    }
    // NSWindow が validateMenuItem: を持たない OS もあるので、確かめてから呼ぶ
    if ([NSWindow instancesRespondToSelector:@selector(validateMenuItem:)]) {
        return [super validateMenuItem:item];
    }
    return YES;
}

// Esc で集中モードを終える。ただし日本語の変換中の Esc は、変換の取り消しに使うのでそのまま通す
- (void)sendEvent:(NSEvent *)event
{
    if ([event type] == NSKeyDown && [event keyCode] == AW_KEY_ESCAPE
        && ([event modifierFlags] & (NSCommandKeyMask | NSAlternateKeyMask | NSControlKeyMask)) == 0) {
        NSResponder *first = [self firstResponder];
        BOOL composing = [first isKindOfClass:[NSTextView class]] && [(NSTextView *)first hasMarkedText];
        id owner = [self delegate];
        if (!composing && [owner respondsToSelector:@selector(toggleFocusMode:)]) {
            [owner performSelector:@selector(toggleFocusMode:) withObject:self];
            return;
        }
    }
    [super sendEvent:event];
}

+ (void)hideMenuBar
{
    // すべて隠す。マウスを画面の上の端に持っていったときだけメニューバーを出す
    SetSystemUIMode(kUIModeAllHidden, kUIOptionAutoShowMenuBar);
}

+ (void)showMenuBar
{
    SetSystemUIMode(kUIModeNormal, 0);
}

@end


// 電池の残り（%）を調べる。電池の無い Mac（デスクトップ）なら NO
static BOOL AWReadBattery(int *percent, BOOL *charging, BOOL *onAC)
{
    BOOL found = NO;
    CFTypeRef info = IOPSCopyPowerSourcesInfo();
    if (info == NULL) {
        return NO;
    }
    CFArrayRef list = IOPSCopyPowerSourcesList(info);
    if (list != NULL) {
        CFIndex i;
        for (i = 0; i < CFArrayGetCount(list) && !found; i++) {
            CFDictionaryRef source = IOPSGetPowerSourceDescription(info, CFArrayGetValueAtIndex(list, i));
            if (source == NULL) {
                continue;
            }
            CFNumberRef current = (CFNumberRef)CFDictionaryGetValue(source, CFSTR(kIOPSCurrentCapacityKey));
            CFNumberRef max = (CFNumberRef)CFDictionaryGetValue(source, CFSTR(kIOPSMaxCapacityKey));
            int cur = 0, maxValue = 0;
            if (current == NULL || max == NULL
                || !CFNumberGetValue(current, kCFNumberIntType, &cur)
                || !CFNumberGetValue(max, kCFNumberIntType, &maxValue) || maxValue <= 0) {
                continue;
            }
            *percent = MIN(100, MAX(0, (cur * 100 + maxValue / 2) / maxValue));
            CFBooleanRef isCharging = (CFBooleanRef)CFDictionaryGetValue(source, CFSTR(kIOPSIsChargingKey));
            *charging = (isCharging != NULL && CFBooleanGetValue(isCharging));
            CFStringRef state = (CFStringRef)CFDictionaryGetValue(source, CFSTR(kIOPSPowerSourceStateKey));
            *onAC = (state != NULL && CFStringCompare(state, CFSTR(kIOPSACPowerValue), 0) == kCFCompareEqualTo);
            found = YES;
        }
        CFRelease(list);
    }
    CFRelease(info);
    return found;
}

// 数字を 3 桁ごとにカンマで区切る
static NSString *AWFocusNumber(unsigned int n)
{
    NSMutableString *s = [NSMutableString stringWithFormat:@"%u", n];
    int i;
    for (i = (int)[s length] - 3; i > 0; i -= 3) {
        [s insertString:@"," atIndex:i];
    }
    return s;
}

@implementation AWFocusInfoView

- (void)dealloc
{
    [timer invalidate];
    [timer release];
    [super dealloc];
}

// ウインドウに置かれたら時計を動かし、外されたら止める
// （タイマーはこの部品を握っているので、止めないといつまでも消えない）
- (void)viewDidMoveToWindow
{
    [timer invalidate];
    [timer release];
    timer = nil;
    if ([self window] != nil) {
        timer = [[NSTimer scheduledTimerWithTimeInterval:30.0
                                                  target:self
                                                selector:@selector(tick:)
                                                userInfo:nil
                                                 repeats:YES] retain];
    }
}

- (void)tick:(NSTimer *)aTimer
{
    [self setNeedsDisplay:YES];
}

- (void)setCount:(unsigned int)aCount
{
    if (count != aCount) {
        count = aCount;
        [self setNeedsDisplay:YES];
    }
}

- (BOOL)isOpaque
{
    return NO;   // 背景はウインドウの色（紙の色）のまま
}

- (void)drawRect:(NSRect)rect
{
    NSColor *gray = [NSColor colorWithCalibratedWhite:0.55 alpha:1.0];
    NSDictionary *attributes = [NSDictionary dictionaryWithObjectsAndKeys:
                                   [NSFont systemFontOfSize:11.0], NSFontAttributeName,
                                   gray, NSForegroundColorAttributeName, nil];
    NSRect bounds = [self bounds];
    float x = NSMaxX(bounds) - 24;   // 右から左へ並べていく
    float y = floor(NSMidY(bounds) - 7);

    // 電池（電池の無い Mac では出さない）
    int percent = 0;
    BOOL charging = NO, onAC = NO;
    if (AWReadBattery(&percent, &charging, &onAC)) {
        NSString *label = [NSString stringWithFormat:@"%d%%", percent];
        if (charging) {
            label = [AWStr("充電中 ") stringByAppendingString:label];
        }
        NSSize size = [label sizeWithAttributes:attributes];
        x -= size.width;
        [label drawAtPoint:NSMakePoint(x, y) withAttributes:attributes];
        x -= 6;

        // 電池の形：枠・右の出っぱり・残りの分だけ塗る（少ないときは赤みを帯びる）
        NSRect body = NSMakeRect(x - 24, floor(NSMidY(bounds) - 5) + 0.5, 21, 10);
        [gray set];
        NSFrameRectWithWidth(NSInsetRect(body, -0.5, -0.5), 1.0);
        NSRectFill(NSMakeRect(NSMaxX(body) + 0.5, NSMidY(body) - 2, 2, 4));
        NSRect fill = NSInsetRect(body, 1.5, 1.5);
        fill.size.width = floor(fill.size.width * percent / 100.0 + 0.5);
        if (percent <= 15 && !onAC) {
            [[NSColor colorWithCalibratedRed:0.80 green:0.35 blue:0.30 alpha:1.0] set];
        }
        NSRectFill(fill);
        x -= 24 + 18;
    }

    // 時計（24 時間で）
    NSString *clock = [[NSCalendarDate calendarDate] descriptionWithCalendarFormat:@"%H:%M"];
    NSSize size = [clock sizeWithAttributes:attributes];
    x -= size.width;
    [clock drawAtPoint:NSMakePoint(x, y) withAttributes:attributes];
    x -= 18;

    // 字数
    NSString *countText = [NSString stringWithFormat:@"%@%@", AWFocusNumber(count), AWStr("字")];
    size = [countText sizeWithAttributes:attributes];
    x -= size.width;
    [countText drawAtPoint:NSMakePoint(x, y) withAttributes:attributes];
}

@end
