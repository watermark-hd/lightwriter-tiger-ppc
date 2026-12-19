// AWHeading.h
// 見出し 1 個分のデータ（階層・見出しの文字・本文中の位置・親子関係）

#import <Foundation/Foundation.h>

@interface AWHeading : NSObject
{
    int level;                // 1〜3（第 1 階層〜第 3 階層）
    NSString *title;          // 記号を取り除いた見出しの文字
    unsigned int location;    // 見出し行の先頭が、本文の何文字目か
    AWHeading *parent;        // 親の見出し（retain しない。親が子を持つため）
    NSMutableArray *children; // 子の見出し
    NSString *path;           // 親からの経路（例：「第一章/背景」）。カードの結びつけにも使う
    int pathIndex;            // 同じ経路の見出しが複数あるとき、本文の先頭から何番目か（0 から）
    NSString *shortName;      // 見出し一覧にだけ出す短い名前（付けていなければ nil。本文は変わらない）
    NSString *filePath;       // 日記で、ほかの月のファイルの見出しならそのファイル。今の本文の見出しなら nil
}

- (id)initWithLevel:(int)aLevel title:(NSString *)aTitle location:(unsigned int)aLocation;

- (int)level;
- (NSString *)title;
- (unsigned int)location;
- (void)setLocation:(unsigned int)aLocation;

// 階層と見出しの文字が同じなら YES（一覧を作り直す必要があるかの判定に使う）
- (BOOL)isSameHeadingAs:(AWHeading *)other;

- (AWHeading *)parent;
- (void)setParent:(AWHeading *)aParent;
- (NSArray *)children;
- (void)addChild:(AWHeading *)child;
- (NSString *)path;
- (void)setPath:(NSString *)aPath;
- (int)pathIndex;
- (void)setPathIndex:(int)anIndex;

// 短い名前（付けていなければ nil）。displayName は一覧に出す名前（短い名前か、無ければ本文の見出し）
- (NSString *)shortName;
- (void)setShortName:(NSString *)aName;
- (NSString *)displayName;

// 日記：ほかの月のファイルの見出しなら、そのファイルの場所（今の本文の見出しなら nil）
- (NSString *)filePath;
- (void)setFilePath:(NSString *)aPath;

@end
