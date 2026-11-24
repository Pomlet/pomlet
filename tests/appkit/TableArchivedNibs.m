#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

static unsigned awakenings;
@interface ArchiveCell : NSView
@end
@implementation ArchiveCell
- (void)encodeWithCoder:(NSCoder *)coder {
    [super encodeWithCoder:coder];
    [coder encodeObject:@"archive-cell" forKey:@"NSReuseIdentifierKey"];
}
- (void)awakeFromNib { awakenings++; }
@end

@interface NibContents : NSObject <NSCoding>
@end
@implementation NibContents
- (Class)classForKeyedArchiver { return NSClassFromString(@"NSIBObjectData"); }
- (void)encodeWithCoder:(NSCoder *)coder {
    ArchiveCell *cell = [[[ArchiveCell alloc] initWithFrame:NSMakeRect(0, 0, 80, 24)] autorelease];
    [coder encodeObject:@"owner" forKey:@"NSRoot"];
    [coder encodeObject:@[cell] forKey:@"NSObjectsKeys"];
    [coder encodeObject:@[@"owner"] forKey:@"NSObjectsValues"];
    [coder encodeObject:@[] forKey:@"NSConnections"];
    [coder encodeObject:@[] forKey:@"NSVisibleWindows"];
}
- (id)initWithCoder:(NSCoder *)coder { return [super init]; }
@end

static NSData *archive(id object, NSString *key) {
    NSMutableData *data = [NSMutableData data];
    NSKeyedArchiver *coder = [[NSKeyedArchiver alloc] initForWritingWithMutableData:data];
    [coder encodeObject:object forKey:key];
    [coder finishEncoding];
    [coder release];
    return data;
}

@interface EmbeddedNib : NSObject <NSCoding>
@end
@implementation EmbeddedNib
- (Class)classForKeyedArchiver { return [NSNib class]; }
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:archive([[[NibContents alloc] init] autorelease], @"IB.objectdata") forKey:@"NSNibFileData"];
    [coder encodeBool:YES forKey:@"NSNibFileIsKeyed"];
}
- (id)initWithCoder:(NSCoder *)coder { return [super init]; }
@end

@interface ArchivedTable : NSObject <NSCoding>
@end
@implementation ArchivedTable
- (Class)classForKeyedArchiver { return [NSTableView class]; }
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeRect:NSMakeRect(0, 0, 200, 100) forKey:@"NSFrame"];
    [coder encodeInt:256 forKey:@"NSvFlags"];
    [coder encodeObject:@[] forKey:@"NSTableColumns"];
    [coder encodeFloat:24 forKey:@"NSRowHeight"];
    EmbeddedNib *nib = [[[EmbeddedNib alloc] init] autorelease];
    [coder encodeObject:@{@"archive-cell":nib} forKey:@"NSTableViewArchivedReusableViewsKey"];
}
- (id)initWithCoder:(NSCoder *)coder { return [super init]; }
@end

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSData *data = archive([[[ArchivedTable alloc] init] autorelease], NSKeyedArchiveRootObjectKey);
        NSTableView *table = [NSKeyedUnarchiver unarchiveObjectWithData:data];
        assert(table.registeredNibsByIdentifier.count == 1);
        NSNib *nib = table.registeredNibsByIdentifier[@"archive-cell"];
        NSArray *objects = nil;
        assert([nib instantiateWithOwner:nil topLevelObjects:&objects]);
        assert(objects.count == 1 && [objects[0] isKindOfClass:[ArchiveCell class]]);
        NSView *first = objects[0];
        assert([first.identifier isEqual:@"archive-cell"] && awakenings == 1);
        NSView *second = [table makeViewWithIdentifier:@"archive-cell" owner:nil];
        assert(second && second != first && [second.identifier isEqual:@"archive-cell"]);
        assert(awakenings == 2);
        assert([table makeViewWithIdentifier:@"unknown" owner:nil] == nil);
        puts("TABLE ARCHIVED NIBS PASS registry, real nested instantiation, identifiers and one awake per instance");
    }
}
