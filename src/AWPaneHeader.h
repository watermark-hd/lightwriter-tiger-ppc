// AWPaneHeader.h
// 見出し一覧・カード欄の上につける細い帯（欄ごとの小さなツールバー）。
//
//  ┌ カード（3 枚）        追加＋ ┐   ← 右端から順にボタンを置く
//
// 帯の高さは AW_PANE_HEADER_HEIGHT。ボタンは右端に寄せて並べ、
// 幅が変わっても自動で右端についていく（autoresizing＝親の大きさに合わせて自動で動く設定）。

#import <Cocoa/Cocoa.h>

#define AW_PANE_HEADER_HEIGHT 24.0

@interface AWPaneHeader : NSView
{
    NSTextField *titleField;
    float buttonsWidth;   // 右端に並べたボタンの合計の幅
}

- (id)initWithFrame:(NSRect)frame title:(NSString *)title;
- (void)setTitle:(NSString *)title;

// 右端にボタンを足す（後から足したものほど左に並ぶ）。作ったボタンを返す
- (NSButton *)addButtonWithTitle:(NSString *)title
                          target:(id)target
                          action:(SEL)action
                         toolTip:(NSString *)toolTip;

@end
