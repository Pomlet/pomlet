#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>
#include <unistd.h>

@interface CountingFileManager : NSFileManager
@property NSUInteger reads;
@end

@implementation CountingFileManager
- (NSArray *)contentsOfDirectoryAtURL:(NSURL *)url includingPropertiesForKeys:(NSArray *)keys
                             options:(NSDirectoryEnumerationOptions)options error:(NSError **)error
{
    ++_reads;
    return [super contentsOfDirectoryAtURL:url includingPropertiesForKeys:keys
                                  options:options error:error];
}
@end

@interface NSObject (FilePanelDataSource)
- (NSInteger)outlineView:(NSOutlineView *)view numberOfChildrenOfItem:(id)item;
- (id)outlineView:(NSOutlineView *)view child:(NSInteger)index ofItem:(id)item;
- (void)setRootURL:(NSURL *)url;
- (void)reload;
@end

// The panel's listing is a snapshot of its folder, read once per -reload (upstream's flat data source; the old
// one reread on each child count).

int main(void)
{
    @autoreleasepool {
        CountingFileManager *manager = [[CountingFileManager alloc] init];
        NSString *root = [NSTemporaryDirectory() stringByAppendingPathComponent:
            [[NSProcessInfo processInfo] globallyUniqueString]];
        assert([manager createDirectoryAtPath:root withIntermediateDirectories:NO
                                  attributes:nil error:NULL]);
        for (NSString *name in @[@"a", @"b", @"c"])
            assert([manager createFileAtPath:[root stringByAppendingPathComponent:name]
                                   contents:[NSData data] attributes:nil]);
        NSURL *url = [NSURL fileURLWithPath:root isDirectory:YES];
        id source = [[NSClassFromString(@"_NSFileSystemDataSource") alloc] init];
        assert(source != nil);
        [source setValue:manager forKey:@"fileManager"];
        [source setRootURL:url];
        [source reload];
        assert([source outlineView:nil numberOfChildrenOfItem:nil] == 3);
        assert(manager.reads == 1);
        id first = [source outlineView:nil child:0 ofItem:nil];
        for (NSInteger i = 0; i < 3; ++i)
            assert([source outlineView:nil child:i ofItem:nil] != nil);
        assert(manager.reads == 1);

        // A mutation between count and child requests must not change that batch.
        assert(unlink([[root stringByAppendingPathComponent:@"a"] fileSystemRepresentation]) == 0);
        assert([source outlineView:nil child:0 ofItem:nil] == first);
        assert([source outlineView:nil child:2 ofItem:nil] != nil);
        assert(manager.reads == 1);
        [source reload];
        assert([source outlineView:nil numberOfChildrenOfItem:nil] == 2);
        assert(manager.reads == 2);
        assert([[[source outlineView:nil child:0 ofItem:nil] lastPathComponent] isEqualToString:@"b"]);
        assert(manager.reads == 2);
        [source release];
        assert([[NSFileManager defaultManager] removeItemAtPath:root error:NULL]);
        [manager release];
        puts("FILE PANEL SNAPSHOT PASS coherent-children+refresh+bounded-reads");
    }
}
