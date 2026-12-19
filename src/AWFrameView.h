// AWFrameView.h
// 新しい macOS（10.10 以降）用の、ウインドウの細い枠と、右端に重なった紙の絵。
// 新しい macOS ではタイトルバーも欄も白く、白い壁紙の上でウインドウの境目がわからなかったため（2026-12-19）。
// Tiger〜10.9 はメタル調のウインドウそのものが枠になるので、この部品は使わない。

#import <Cocoa/Cocoa.h>

@interface AWFrameView : NSView
{
    NSRect paperRect;   // 枠の内側（3 つの欄を並べる所）
    int sheetCount;     // 重なって見える紙の枚数
    BOOL showsSheets;   // 紙の重なりを描くか（環境設定）
}

// この枠を使う OS なら YES（10.10 以降）
+ (BOOL)isSupported;

// 左の枠の幅と、右の枠の幅（紙の重なりを出すときは、その分だけ広い）
+ (float)leftMargin;
+ (float)rightMarginWithSheets:(BOOL)flag;

- (void)setPaperRect:(NSRect)rect showsSheets:(BOOL)flag;

// 原稿のページ数から、重なって見える紙の枚数を決める（長く書くほど厚くなる）
- (void)setPageCount:(unsigned int)pages;

@end
