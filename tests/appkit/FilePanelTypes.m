#import <AppKit/AppKit.h>
#import <dispatch/dispatch.h>
#include <assert.h>
#include <stdio.h>

@interface NSObject (FixtureContentType)
+ (id)importedTypeWithIdentifier:(NSString *)identifier;
- (NSString *)identifier;
@end

static NSView *findView(NSView *view, Class type)
{
    if ([view isKindOfClass:type])
        return view;
    for (NSView *child in view.subviews) {
        NSView *found = findView(child, type);
        if (found != nil)
            return found;
    }
    return nil;
}

static NSTextField *nameField(NSView *view)
{
    if ([view isKindOfClass:[NSTextField class]] && [(NSTextField *)view isEditable])
        return (NSTextField *)view;
    for (NSView *child in view.subviews) {
        NSTextField *field = nameField(child);
        if (field != nil)
            return field;
    }
    return nil;
}

static NSButton *button(NSView *view, NSString *title)
{
    if ([view isKindOfClass:[NSButton class]] && [[(NSButton *)view title] isEqualToString:title])
        return (NSButton *)view;
    for (NSView *child in view.subviews) {
        NSButton *found = button(child, title);
        if (found != nil)
            return found;
    }
    return nil;
}

static NSString *directory(void)
{
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:
        [[NSProcessInfo processInfo] globallyUniqueString]];
    assert([[NSFileManager defaultManager] createDirectoryAtPath:path
        withIntermediateDirectories:NO attributes:nil error:NULL]);
    return path;
}

@interface SaveTypeDriver : NSObject
@property(retain) NSSavePanel *panel;
@property(copy) NSString *name;
@property(copy) NSString *choice;
@property BOOL sent;
@property BOOL prompted;
@property BOOL declined;
@property BOOL cancelled;
@property BOOL timedOut;
@property double deadline;
- (void)tick:(NSTimer *)timer;
@end

@implementation SaveTypeDriver
- (void)tick:(NSTimer *)timer
{
    if ([NSDate timeIntervalSinceReferenceDate] > _deadline) {
        _timedOut = YES;
        [NSApp abortModal];
        [_panel.sheetParent endSheet:_panel returnCode:NSModalResponseCancel];
        [timer invalidate];
    } else if (_sent && NSApp.modalWindow != nil && !_prompted) {
        NSButton *option = button(NSApp.modalWindow.contentView, _choice);
        assert(option != nil);
        _prompted = YES;
        _declined = [_choice isEqualToString:@"Cancel"];
        [option performClick:nil];
    } else if (_declined && !_cancelled && NSApp.modalWindow == nil && _panel.sheetParent != nil) {
        _cancelled = YES;
        assert(_panel.URL == nil);
        [_panel performSelector:NSSelectorFromString(@"_cancel:") withObject:nil];
    } else if (!_sent && _panel.sheetParent != nil) {
        _sent = YES;
        NSTextField *field = nameField(_panel.contentView);
        assert(field != nil && [_panel makeFirstResponder:field]);
        [(id)field.currentEditor insertText:_name];
        dispatch_async(dispatch_get_main_queue(), ^{
            [self.panel performSelector:NSSelectorFromString(@"_selectFile:") withObject:nil];
        });
    }
}
- (void)dealloc { [_panel release]; [_name release]; [_choice release]; [super dealloc]; }
@end

static void checkSave(NSWindow *parent, NSArray *types, NSArray *contentTypes, NSString *name,
                      BOOL others, NSString *choice, NSString *expected)
{
    NSString *root = directory();
    SaveTypeDriver *driver = [[SaveTypeDriver alloc] init];
    driver.panel = [NSSavePanel savePanel];
    [driver.panel setReleasedWhenClosed:NO];
    driver.panel.directoryURL = [NSURL fileURLWithPath:root isDirectory:YES];
    if (contentTypes != nil) {
        driver.panel.allowedContentTypes = contentTypes;
        assert([driver.panel.allowedContentTypes isEqualToArray:contentTypes]);
    } else {
        driver.panel.allowedFileTypes = types;
    }
    assert(!driver.panel.allowsOtherFileTypes);
    driver.panel.allowsOtherFileTypes = others;
    assert(driver.panel.allowsOtherFileTypes == others);
    driver.panel.nameFieldStringValue = @"suggested.docx";
    driver.name = name;
    driver.choice = choice;
    driver.deadline = [NSDate timeIntervalSinceReferenceDate] + 5;
    __block NSUInteger callbacks = 0;
    [driver.panel beginSheetModalForWindow:parent completionHandler:^(NSModalResponse response) {
        assert([NSThread isMainThread] && callbacks == 0);
        if (expected == nil) {
            assert(response == NSModalResponseCancel && driver.panel.URL == nil);
        } else {
            assert(response == NSModalResponseOK);
            assert([driver.panel.URL.path isEqualToString:[root stringByAppendingPathComponent:expected]]);
            NSData *payload = [@"File type panel round trip\n" dataUsingEncoding:NSUTF8StringEncoding];
            assert([payload writeToURL:driver.panel.URL options:NSDataWritingAtomic error:NULL]);
            assert([[NSData dataWithContentsOfURL:driver.panel.URL] isEqualToData:payload]);
        }
        ++callbacks;
    }];
    NSTimer *timer = [NSTimer timerWithTimeInterval:0.01 target:driver
        selector:@selector(tick:) userInfo:nil repeats:YES];
    [[NSRunLoop currentRunLoop] addTimer:timer forMode:NSDefaultRunLoopMode];
    [[NSRunLoop currentRunLoop] addTimer:timer forMode:NSModalPanelRunLoopMode];
    while (callbacks == 0 && [NSDate timeIntervalSinceReferenceDate] < driver.deadline + 1)
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
            beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
    [timer invalidate];
    assert(!driver.timedOut && callbacks == 1 && driver.prompted == (choice != nil));
    [driver.panel close];
    [driver release];
    assert([[NSFileManager defaultManager] removeItemAtPath:root error:NULL]);
}

static NSInteger row(NSOutlineView *tree, NSString *name)
{
    for (NSInteger i = 0; i < tree.numberOfRows; ++i) {
        if ([[[tree itemAtRow:i] lastPathComponent] isEqualToString:name])
            return i;
    }
    assert(!"Owned entry missing");
    return -1;
}

static void choose(NSOpenPanel *panel, NSOutlineView *tree, NSString *name)
{
    [tree selectRowIndexes:[NSIndexSet indexSetWithIndex:row(tree, name)] byExtendingSelection:NO];
    [panel performSelector:NSSelectorFromString(@"_selectFile:") withObject:nil];
}

static void clickRow(NSOpenPanel *panel, NSOutlineView *tree, NSString *name, NSEventModifierFlags flags)
{
    NSInteger index = row(tree, name);
    NSRect cell = [tree frameOfCellAtColumn:0 row:index];
    NSPoint point = NSMakePoint(NSMidX(cell), NSMidY(cell));
    assert([tree rowAtPoint:point] == index);
    NSPoint location = [tree convertPoint:point toView:nil];
    NSEvent *up = [NSEvent mouseEventWithType:NSEventTypeLeftMouseUp location:location
        modifierFlags:flags timestamp:0 windowNumber:panel.windowNumber context:nil
        eventNumber:1 clickCount:1 pressure:0];
    NSEvent *down = [NSEvent mouseEventWithType:NSEventTypeLeftMouseDown location:location
        modifierFlags:flags timestamp:0 windowNumber:panel.windowNumber context:nil
        eventNumber:1 clickCount:1 pressure:1];
    [NSApp postEvent:up atStart:YES];
    [tree mouseDown:down];
    [NSApp nextEventMatchingMask:NSEventMaskLeftMouseUp untilDate:[NSDate date]
        inMode:NSEventTrackingRunLoopMode dequeue:YES];
}

static void checkOpen(NSWindow *parent)
{
    NSFileManager *manager = [NSFileManager defaultManager];
    NSString *root = directory();
    for (NSString *name in @[@"letter.DOCX", @"notes.txt", @"image.png"])
        assert([[@"Owned file\n" dataUsingEncoding:NSUTF8StringEncoding]
            writeToFile:[root stringByAppendingPathComponent:name] atomically:YES]);
    assert([manager createDirectoryAtPath:[root stringByAppendingPathComponent:@"child"]
        withIntermediateDirectories:NO attributes:nil error:NULL]);
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    [panel setReleasedWhenClosed:NO];
    panel.directoryURL = [NSURL fileURLWithPath:root isDirectory:YES];
    panel.allowedFileTypes = @[@"docx"];
    __block NSUInteger callbacks = 0;
    [panel beginSheetModalForWindow:parent completionHandler:^(NSModalResponse response) {
        assert(response == NSModalResponseOK && panel.URLs.count == 1);
        assert([panel.URL.lastPathComponent isEqualToString:@"letter.DOCX"]);
        ++callbacks;
    }];
    NSOutlineView *tree = (NSOutlineView *)findView(panel.contentView, [NSOutlineView class]);
    assert(tree != nil && !tree.allowsMultipleSelection);
    assert([[tree preparedCellAtColumn:0 row:row(tree, @"letter.DOCX")] isEnabled]);
    assert(![[tree preparedCellAtColumn:0 row:row(tree, @"notes.txt")] isEnabled]);
    clickRow(panel, tree, @"notes.txt", 0);
    assert(tree.selectedRowIndexes.count == 0);
    choose(panel, tree, @"notes.txt");
    assert(callbacks == 0 && panel.URL == nil && parent.attachedSheet == panel);
    clickRow(panel, tree, @"letter.DOCX", 0);
    assert([tree isRowSelected:row(tree, @"letter.DOCX")]);
    panel.allowedFileTypes = @[@"txt"];
    assert(tree.selectedRowIndexes.count == 0);
    panel.allowedFileTypes = @[@"docx"];
    choose(panel, tree, @"child");
    assert(callbacks == 0 && [panel.directoryURL.lastPathComponent isEqualToString:@"child"]);
    panel.directoryURL = [NSURL fileURLWithPath:root isDirectory:YES];
    panel.allowedFileTypes = @[@"txt"];
    assert([[tree preparedCellAtColumn:0 row:row(tree, @"notes.txt")] isEnabled]);
    assert(![[tree preparedCellAtColumn:0 row:row(tree, @"letter.DOCX")] isEnabled]);
    panel.allowedFileTypes = @[@"public.text"];
    assert([[tree preparedCellAtColumn:0 row:row(tree, @"notes.txt")] isEnabled]);
    assert(![[tree preparedCellAtColumn:0 row:row(tree, @"image.png")] isEnabled]);
    id image = [NSClassFromString(@"UTType") importedTypeWithIdentifier:@"public.image"];
    panel.allowedContentTypes = @[image];
    assert([[tree preparedCellAtColumn:0 row:row(tree, @"image.png")] isEnabled]);
    assert(![[tree preparedCellAtColumn:0 row:row(tree, @"notes.txt")] isEnabled]);
    panel.allowedFileTypes = @[@"docx"];
    choose(panel, tree, @"letter.DOCX");
    assert(callbacks == 1 && parent.attachedSheet == nil);

    panel.canChooseFiles = NO;
    panel.canChooseDirectories = YES;
    [panel beginSheetModalForWindow:parent completionHandler:^(NSModalResponse response) {
        assert(response == NSModalResponseOK && panel.URLs.count == 1);
        assert([panel.URL.lastPathComponent isEqualToString:@"child"]);
        ++callbacks;
    }];
    assert(![[tree preparedCellAtColumn:0 row:row(tree, @"letter.DOCX")] isEnabled]);
    choose(panel, tree, @"letter.DOCX");
    assert(callbacks == 1 && panel.URL == nil);
    choose(panel, tree, @"child");
    assert(callbacks == 2);

    panel.canChooseFiles = YES;
    panel.canChooseDirectories = NO;
    panel.allowedFileTypes = nil;
    panel.allowsMultipleSelection = YES;
    assert(tree.allowsMultipleSelection);
    [panel beginSheetModalForWindow:parent completionHandler:^(NSModalResponse response) {
        assert(response == NSModalResponseOK && panel.URLs.count == 2);
        NSMutableSet *names = [NSMutableSet set];
        for (NSURL *url in panel.URLs)
            [names addObject:url.lastPathComponent];
        assert(([names isEqualToSet:[NSSet setWithArray:@[@"letter.DOCX", @"notes.txt"]]]));
        ++callbacks;
    }];
    clickRow(panel, tree, @"letter.DOCX", 0);
    clickRow(panel, tree, @"notes.txt", NSEventModifierFlagCommand);
    assert(tree.selectedRowIndexes.count == 2);
    tree.allowsEmptySelection = NO;
    clickRow(panel, tree, @"notes.txt", NSEventModifierFlagCommand);
    assert(tree.selectedRowIndexes.count == 1);
    clickRow(panel, tree, @"notes.txt", NSEventModifierFlagCommand);
    assert(tree.selectedRowIndexes.count == 2);
    [panel performSelector:NSSelectorFromString(@"_selectFile:") withObject:nil];
    assert(callbacks == 3);
    [panel beginSheetModalForWindow:parent completionHandler:^(NSModalResponse response) {
        assert(response == NSModalResponseCancel && panel.URL == nil && panel.URLs.count == 0);
        ++callbacks;
    }];
    [panel performSelector:NSSelectorFromString(@"_cancel:") withObject:nil];
    assert(callbacks == 4);
    [panel close];
    assert([manager removeItemAtPath:root error:NULL]);
}

static void checkOpenRanges(NSWindow *parent)
{
    NSString *root = directory();
    NSFileManager *manager = [NSFileManager defaultManager];
    for (NSString *name in @[@"first.pomlet-a", @"middle.pomlet-b", @"last.pomlet-c"])
        assert([[@"Owned range file\n" dataUsingEncoding:NSUTF8StringEncoding]
            writeToFile:[root stringByAppendingPathComponent:name] atomically:YES]);
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    [panel setReleasedWhenClosed:NO];
    panel.directoryURL = [NSURL fileURLWithPath:root isDirectory:YES];
    panel.allowsMultipleSelection = YES;
    __block NSArray *allowed = nil;
    __block NSUInteger callbacks = 0;
    [panel beginSheetModalForWindow:parent completionHandler:^(NSModalResponse response) {
        assert(response == NSModalResponseOK && panel.URLs.count == 2);
        for (NSURL *url in panel.URLs)
            assert([allowed containsObject:url.pathExtension]);
        ++callbacks;
    }];
    // The panel lists its folder once it is on screen; the allowed types then apply to the listing.
    NSOutlineView *tree = (NSOutlineView *)findView(panel.contentView, [NSOutlineView class]);
    assert(tree.numberOfRows == 3);
    NSString *firstName = [[tree itemAtRow:0] lastPathComponent];
    NSString *blockedName = [[tree itemAtRow:1] lastPathComponent];
    NSString *lastName = [[tree itemAtRow:2] lastPathComponent];
    allowed = @[[firstName pathExtension], [lastName pathExtension]];
    panel.allowedFileTypes = allowed;
    NSInteger first = 0, last = 2;
    clickRow(panel, tree, firstName, 0);
    clickRow(panel, tree, lastName, NSEventModifierFlagShift);
    assert(tree.selectedRowIndexes.count == 2 && ![tree isRowSelected:row(tree, blockedName)]);
    [tree deselectAll:nil];
    NSRect startCell = [tree frameOfCellAtColumn:0 row:first];
    NSRect endCell = [tree frameOfCellAtColumn:0 row:last];
    NSPoint start = [tree convertPoint:NSMakePoint(NSMidX(startCell), NSMidY(startCell)) toView:nil];
    NSPoint end = [tree convertPoint:NSMakePoint(NSMidX(endCell), NSMidY(endCell)) toView:nil];
    NSEvent *up = [NSEvent mouseEventWithType:NSEventTypeLeftMouseUp location:end modifierFlags:0
        timestamp:0 windowNumber:panel.windowNumber context:nil eventNumber:2 clickCount:1 pressure:0];
    NSEvent *drag = [NSEvent mouseEventWithType:NSEventTypeLeftMouseDragged location:end modifierFlags:0
        timestamp:0 windowNumber:panel.windowNumber context:nil eventNumber:2 clickCount:1 pressure:1];
    NSEvent *down = [NSEvent mouseEventWithType:NSEventTypeLeftMouseDown location:start modifierFlags:0
        timestamp:0 windowNumber:panel.windowNumber context:nil eventNumber:2 clickCount:1 pressure:1];
    [NSApp postEvent:up atStart:YES];
    [NSApp postEvent:drag atStart:YES];
    [tree mouseDown:down];
    assert(tree.selectedRowIndexes.count == 2 && ![tree isRowSelected:row(tree, blockedName)]);
    [panel performSelector:NSSelectorFromString(@"_selectFile:") withObject:nil];
    assert(callbacks == 1);
    [panel close];
    assert([manager removeItemAtPath:root error:NULL]);
}

int main(void)
{
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *parent = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 600, 480)
            styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
        [parent setReleasedWhenClosed:NO];
        [parent makeKeyAndOrderFront:nil];
        checkSave(parent, @[@"docx"], nil, @"new report", NO, nil, @"new report.docx");
        checkSave(parent, @[@"docx"], nil, @"report.DOCX", NO, nil, @"report.DOCX");
        checkSave(parent, @[@"docx"], nil, @"release.pomlet-unregistered-1027", NO, nil,
            @"release.pomlet-unregistered-1027.docx");
        checkSave(parent, @[@"docx"], nil, @"report.txt", NO, @"Use .docx", @"report.docx");
        checkSave(parent, @[@"docx"], nil, @"report.txt", NO, @"Cancel", nil);
        checkSave(parent, @[@"docx"], nil, @"report.txt", YES, @"Use .txt", @"report.txt");
        checkSave(parent, @[@"tar.gz"], nil, @"archive", NO, nil, @"archive.tar.gz");
        checkSave(parent, nil, @[], @"no-extension", NO, nil, @"no-extension");
        checkSave(parent, @[@"public.plain-text"], nil, @"legacy-uti", NO, nil, @"legacy-uti.txt");
        [[NSBundle bundleWithPath:@"/System/Library/Frameworks/UniformTypeIdentifiers.framework"] load];
        id plain = [NSClassFromString(@"UTType") importedTypeWithIdentifier:@"public.plain-text"];
        assert(plain != nil);
        checkSave(parent, nil, @[plain], @"modern-uti", NO, nil, @"modern-uti.txt");
        NSSavePanel *panel = [NSSavePanel savePanel];
        [panel setReleasedWhenClosed:NO];
        panel.allowedFileTypes = @[@"txt"];
        assert([[panel requiredFileType] isEqualToString:@"txt"]);
        assert(panel.allowedContentTypes.count != 0);
        @try { panel.allowedFileTypes = @[]; assert(!"Empty types accepted"); }
        @catch (NSException *exception) { assert([exception.name isEqualToString:NSInvalidArgumentException]); }
        panel.allowedFileTypes = @[@"public.plain-text"];
        assert([[panel requiredFileType] isEqualToString:@"public.plain-text"]);
        [panel setRequiredFileType:@"docx"];
        assert([panel.allowedFileTypes isEqualToArray:@[@"docx"]]);
        NSString *navigationRoot = directory();
        NSString *child = [navigationRoot stringByAppendingPathComponent:@"child"];
        assert([[NSFileManager defaultManager] createDirectoryAtPath:child
            withIntermediateDirectories:NO attributes:nil error:NULL]);
        panel.directoryURL = [NSURL fileURLWithPath:navigationRoot isDirectory:YES];
        panel.nameFieldStringValue = @"suggested.docx";
        __block NSUInteger navigationCallbacks = 0;
        [panel beginSheetModalForWindow:parent completionHandler:^(NSModalResponse response) {
            assert(response == NSModalResponseCancel);
            ++navigationCallbacks;
        }];
        NSTextField *field = nameField(panel.contentView);
        assert(field != nil && [panel makeFirstResponder:field]);
        [(id)field.currentEditor insertText:@"child"];
        [panel performSelector:NSSelectorFromString(@"_selectFile:") withObject:nil];
        assert(navigationCallbacks == 0 && parent.attachedSheet == panel);
        assert([panel.directoryURL.path isEqualToString:child]);
        [panel performSelector:NSSelectorFromString(@"_cancel:") withObject:nil];
        assert(navigationCallbacks == 1);
        assert([[NSFileManager defaultManager] removeItemAtPath:navigationRoot error:NULL]);
        [panel close];
        checkOpen(parent);
        checkOpenRanges(parent);
        [parent close]; [parent release];
        puts("FILE PANEL TYPES PASS extensions+UTI+modern-types+confirmation+live-filter+directory+command-click+shift+drag+multiple+cancel");
    }
}
