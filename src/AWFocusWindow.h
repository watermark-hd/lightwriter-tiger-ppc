// AWFocusWindow.h
// 集中モード（画面いっぱいに本文だけを出す）のための部品。
//
//  ┌──────────────────────────────────────┐
//  │                          12,345字   15:42   [■■■□] 85% │ ← AWFocusInfoView（上の細い帯）
//  │          ┌───────────────────┐            │
//  │          │ 本文（いつもの本文欄を      │            │
//  │          │ このウインドウに移して使う）│            │
//  │          └───────────────────┘            │
//  └──────────────────────────────────────┘
//
// ・メニューバーと Dock は隠す（マウスを画面の上の端に持っていくとメニューバーが出る）
// ・Esc（日本語の変換中でないとき）で集中モードを終える
// ・このウインドウは「メイン」にもなる。保存（⌘S）などの書類あての命令は、元のウインドウの書類に届ける

#import <Cocoa/Cocoa.h>

// 上の帯の高さ
#define AW_FOCUS_INFO_HEIGHT 26.0

@interface AWFocusWindow : NSWindow
{
}

// 画面いっぱいの、縁のないウインドウを作る
- (id)initWithScreen:(NSScreen *)screen;

// メニューバーと Dock を隠す／元に戻す（Carbon の SetSystemUIMode。10.2 から使える）
+ (void)hideMenuBar;
+ (void)showMenuBar;

@end


// 上の帯：字数・時計・電池の残りを小さく薄く出す（30 秒ごとに描き直すだけなので軽い）
@interface AWFocusInfoView : NSView
{
    NSTimer *timer;
    unsigned int count;   // 全体の字数
}

- (void)setCount:(unsigned int)aCount;

@end
