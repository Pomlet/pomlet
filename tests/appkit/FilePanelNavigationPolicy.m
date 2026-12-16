#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

static NSOutlineView *findOutline(NSView *view)
{
    if ([view isKindOfClass:[NSOutlineView class]])
        return (NSOutlineView *)view;
    for (NSView *child in view.subviews) {
        NSOutlineView *found = findOutline(child);
        if (found != nil)
            return found;
    }
    return nil;
}

static NSInteger row(NSOutlineView *tree, NSString *name)
{
    for (NSInteger index = 0; index < tree.numberOfRows; ++index)
        if ([[[tree itemAtRow:index] lastPathComponent] isEqualToString:name])
            return index;
    return -1;
}

static void selectName(NSOutlineView *tree, NSString *name)
{
    NSInteger index = row(tree, name);
    assert(index >= 0);
    [tree selectRowIndexes:[NSIndexSet indexSetWithIndex:index] byExtendingSelection:NO];
}

static NSButton *findReplace(NSView *view)
{
    if ([view isKindOfClass:[NSButton class]] && [[(NSButton *)view title] isEqualToString:@"Replace"])
        return (NSButton *)view;
    for (NSView *child in view.subviews) {
        NSButton *found = findReplace(child);
        if (found != nil)
            return found;
    }
    return nil;
}

@interface PackageReplaceDriver : NSObject
@property BOOL prompted;
@property BOOL timedOut;
@property NSTimeInterval deadline;
@end
@implementation PackageReplaceDriver
- (void)tick:(NSTimer *)timer
{
    if ([NSDate timeIntervalSinceReferenceDate] > _deadline) {
        _timedOut = YES;
        [timer invalidate];
        [NSApp abortModal];
    } else if (!_prompted && NSApp.modalWindow != nil) {
        NSButton *button = findReplace(NSApp.modalWindow.contentView);
        assert(button != nil);
        _prompted = YES;
        [timer invalidate];
        [button performClick:nil];
    }
}
@end

static void hidden(NSString *root, BOOL open)
{
    NSSavePanel *panel = open ? [NSOpenPanel openPanel] : [NSSavePanel savePanel];
    [panel setReleasedWhenClosed:NO];
    [panel setDirectoryURL:[NSURL fileURLWithPath:root isDirectory:YES]];
    // The panel lists its folder once it is shown.
    [panel beginWithCompletionHandler:^(NSModalResponse response) {}];
    NSOutlineView *tree = findOutline(panel.contentView);
    assert(tree != nil && !panel.showsHiddenFiles);
    assert(row(tree, @".secret") == -1 && row(tree, @".hidden-folder") == -1);
    selectName(tree, @"visible.txt");
    panel.showsHiddenFiles = YES;
    assert(row(tree, @".secret") >= 0 && row(tree, @".hidden-folder") >= 0);
    assert([[[tree itemAtRow:tree.selectedRow] lastPathComponent] isEqualToString:@"visible.txt"]);
    selectName(tree, @".secret");
    panel.showsHiddenFiles = NO;
    assert(row(tree, @".secret") == -1 && tree.selectedRowIndexes.count == 0);

    id folder = [tree itemAtRow:row(tree, @"ordinary.backup")];
    [tree expandItem:folder];
    assert(row(tree, @"child.txt") >= 0 && row(tree, @".nested") == -1);
    selectName(tree, @"child.txt");
    panel.showsHiddenFiles = YES;
    assert(row(tree, @".nested") >= 0);
    assert([[[tree itemAtRow:tree.selectedRow] lastPathComponent] isEqualToString:@"child.txt"]);
    panel.showsHiddenFiles = NO;
    assert(row(tree, @".nested") == -1);
    [panel close];
}

static void packages(NSString *root)
{
    NSWorkspace *workspace = [NSWorkspace sharedWorkspace];
    NSString *package = [root stringByAppendingPathComponent:@"Example.app"];
    assert([workspace isFilePackageAtPath:package]);
    assert([workspace isFilePackageAtPath:[root stringByAppendingPathComponent:@"Upper.APP"]]);
    assert([workspace isFilePackageAtPath:[root stringByAppendingPathComponent:@"Document.rtfd"]]);
    assert(![workspace isFilePackageAtPath:[root stringByAppendingPathComponent:@"ordinary.backup"]]);
    assert(![workspace isFilePackageAtPath:[root stringByAppendingPathComponent:@"regular.app"]]);
    assert(![workspace isFilePackageAtPath:[root stringByAppendingPathComponent:@"missing.app"]]);
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    [panel setReleasedWhenClosed:NO];
    panel.directoryURL = [NSURL fileURLWithPath:root isDirectory:YES];
    panel.allowedFileTypes = @[@"app"];
    __block NSUInteger calls = 0;
    [panel beginWithCompletionHandler:^(NSModalResponse response) {
        assert(response == NSModalResponseOK);
        ++calls;
    }];
    NSOutlineView *tree = findOutline(panel.contentView);
    id item = [tree itemAtRow:row(tree, @"Example.app")];
    assert(!panel.treatsFilePackagesAsDirectories && ![tree isExpandable:item]);
    assert([tree isExpandable:[tree itemAtRow:row(tree, @"ordinary.backup")]]);
    selectName(tree, @"Example.app");
    [panel ok:nil];
    assert(calls == 1 && !panel.visible && [panel.URL.path isEqualToString:package]);

    panel.canChooseFiles = NO;
    panel.canChooseDirectories = YES;
    assert(![[tree preparedCellAtColumn:0 row:row(tree, @"Example.app")] isEnabled]);
    panel.treatsFilePackagesAsDirectories = YES;
    assert([tree isExpandable:item]);
    [tree expandItem:item];
    assert(row(tree, @"inside.txt") >= 0);
    selectName(tree, @"inside.txt");
    panel.treatsFilePackagesAsDirectories = NO;
    assert(![tree isExpandable:item] && row(tree, @"inside.txt") == -1);
    assert(tree.selectedRowIndexes.count == 0);
    panel.treatsFilePackagesAsDirectories = YES;
    [panel beginWithCompletionHandler:^(NSModalResponse response) {
        assert(response == NSModalResponseOK);
        ++calls;
    }];
    selectName(tree, @"Example.app");
    [panel ok:nil];
    assert(calls == 2 && [panel.URL.path isEqualToString:package]);
    [panel close];
}

static void savePackage(NSString *root)
{
    NSSavePanel *panel = [NSSavePanel savePanel];
    [panel setReleasedWhenClosed:NO];
    panel.directoryURL = [NSURL fileURLWithPath:root isDirectory:YES];
    panel.allowedFileTypes = @[@"app"];
    __block NSUInteger calls = 0;
    [panel beginWithCompletionHandler:^(NSModalResponse response) {
        assert(response == NSModalResponseOK);
        ++calls;
    }];
    // A save panel lists files only for reference; the name is typed.
    assert(row(findOutline(panel.contentView), @"Example.app") >= 0);
    panel.nameFieldStringValue = @"Example.app";
    PackageReplaceDriver *driver = [[PackageReplaceDriver alloc] init];
    driver.deadline = [NSDate timeIntervalSinceReferenceDate] + 3;
    NSTimer *timer = [NSTimer timerWithTimeInterval:0.01 target:driver
        selector:@selector(tick:) userInfo:nil repeats:YES];
    [[NSRunLoop currentRunLoop] addTimer:timer forMode:NSModalPanelRunLoopMode];
    [panel ok:nil];
    [timer invalidate];
    assert(calls == 1 && driver.prompted && !driver.timedOut && !panel.visible);
    NSString *package = [root stringByAppendingPathComponent:@"Example.app"];
    assert([panel.URL.path isEqualToString:package] && [panel.directoryURL.path isEqualToString:root]);
    assert([[NSFileManager defaultManager] fileExistsAtPath:[package stringByAppendingPathComponent:@"inside.txt"]]);

    panel.treatsFilePackagesAsDirectories = YES;
    panel.nameFieldStringValue = @"Example.app";
    [panel beginWithCompletionHandler:^(NSModalResponse response) {
        assert(response == NSModalResponseCancel);
        ++calls;
    }];
    [panel ok:nil];
    assert(panel.visible && panel.URL == nil && [panel.directoryURL.path isEqualToString:package]);
    [panel cancel:nil];
    assert(calls == 2 && !panel.visible);
    [driver release];
    [panel close];
}

int main(void)
{
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSFileManager *manager = [NSFileManager defaultManager];
        NSString *root = [NSTemporaryDirectory() stringByAppendingPathComponent:
            [[NSProcessInfo processInfo] globallyUniqueString]];
        for (NSString *name in @[@"", @".hidden-folder", @"ordinary.backup", @"Example.app", @"Upper.APP", @"Document.rtfd"])
            assert([manager createDirectoryAtPath:[root stringByAppendingPathComponent:name]
                withIntermediateDirectories:YES attributes:nil error:NULL]);
        for (NSString *name in @[@"visible.txt", @".secret", @"ordinary.backup/child.txt",
                                @"ordinary.backup/.nested", @"Example.app/inside.txt", @"regular.app"])
            assert([manager createFileAtPath:[root stringByAppendingPathComponent:name]
                contents:[NSData data] attributes:nil]);
        hidden(root, NO);
        hidden(root, YES);
        packages(root);
        savePackage(root);
        assert([manager removeItemAtPath:root error:NULL]);
        puts("FILE PANEL NAVIGATION POLICY PASS hidden+live-toggle+selection+packages+expansion+file-directory-modes");
    }
}
