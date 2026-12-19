// AWHeading.m

#import "AWHeading.h"

@implementation AWHeading

- (id)initWithLevel:(int)aLevel title:(NSString *)aTitle location:(unsigned int)aLocation
{
    self = [super init];
    if (self != nil) {
        level = aLevel;
        title = [aTitle copy];
        location = aLocation;
    }
    return self;
}

- (void)dealloc
{
    [title release];
    [children release];
    [path release];
    [filePath release];
    [shortName release];
    [super dealloc];
}

- (NSString *)filePath
{
    return filePath;
}

- (void)setFilePath:(NSString *)aPath
{
    if (aPath != filePath) {
        [filePath release];
        filePath = [aPath copy];
    }
}

- (NSString *)shortName
{
    return shortName;
}

- (void)setShortName:(NSString *)aName
{
    if (aName != shortName) {
        [shortName release];
        shortName = [aName copy];
    }
}

- (NSString *)displayName
{
    return (shortName != nil) ? shortName : title;
}

- (int)level
{
    return level;
}

- (NSString *)title
{
    return title;
}

- (unsigned int)location
{
    return location;
}

- (void)setLocation:(unsigned int)aLocation
{
    location = aLocation;
}

- (BOOL)isSameHeadingAs:(AWHeading *)other
{
    return level == [other level] && [title isEqualToString:[other title]];
}

- (AWHeading *)parent
{
    return parent;
}

- (void)setParent:(AWHeading *)aParent
{
    parent = aParent;   // retain しない（親子でお互いを持つと解放されなくなるため）
}

- (NSArray *)children
{
    return children;
}

- (void)addChild:(AWHeading *)child
{
    if (children == nil) {
        children = [[NSMutableArray alloc] init];
    }
    [children addObject:child];
}

- (NSString *)path
{
    return path;
}

- (void)setPath:(NSString *)aPath
{
    if (path != aPath) {
        [path release];
        path = [aPath copy];
    }
}

- (int)pathIndex
{
    return pathIndex;
}

- (void)setPathIndex:(int)anIndex
{
    pathIndex = anIndex;
}

- (NSString *)description
{
    return [NSString stringWithFormat:@"<AWHeading %d %u %@>", level, location, title];
}

@end
