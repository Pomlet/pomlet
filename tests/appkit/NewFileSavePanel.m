#import <AppKit/AppKit.h>
#import <dispatch/dispatch.h>
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#include "X11WindowPixels.h"

static void capture(NSWindow *window)
{
    const char *path = getenv("POMLET_FILE_PANEL_CAPTURE");
    if (path == NULL)
        return;
    [window displayIfNeeded];
    unsigned width = NSWidth(window.contentView.bounds), height = NSHeight(window.contentView.bounds);
    uint32_t *pixels = malloc(width * height * sizeof(uint32_t));
    assert(pixels != NULL);
    X11WindowReadRGB(window, width, height, pixels);
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
        pixelsWide:width pixelsHigh:height bitsPerSample:8 samplesPerPixel:3 hasAlpha:NO
        isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:width * 3 bitsPerPixel:24];
    for (size_t i = 0; i < (size_t)width * height; ++i) {
        rep.bitmapData[i * 3] = pixels[i] >> 16;
        rep.bitmapData[i * 3 + 1] = pixels[i] >> 8;
        rep.bitmapData[i * 3 + 2] = pixels[i];
    }
    NSData *png = [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
    assert([png writeToFile:[NSString stringWithUTF8String:path] atomically:YES]);
    [rep release];
    free(pixels);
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

static NSButton *saveButton(NSView *view)
{
    if ([view isKindOfClass:[NSButton class]] &&
        [(NSButton *)view action] == NSSelectorFromString(@"_selectFile:"))
        return (NSButton *)view;
    for (NSView *child in view.subviews) {
        NSButton *button = saveButton(child);
        if (button != nil)
            return button;
    }
    return nil;
}

static NSButton *buttonWithTitle(NSView *view, NSString *title)
{
    if ([view isKindOfClass:[NSButton class]] && [[(NSButton *)view title] isEqualToString:title])
        return (NSButton *)view;
    for (NSView *child in view.subviews) {
        NSButton *button = buttonWithTitle(child, title);
        if (button != nil)
            return button;
    }
    return nil;
}

@interface FileEntryDriver : NSObject
@property(retain) NSSavePanel *panel;
@property(copy) NSString *name;
@property(copy) NSString *overwriteChoice;
@property BOOL useReturn;
@property BOOL prompted;
@property BOOL declined;
@property BOOL cancelled;
@property BOOL entered;
@property BOOL timedOut;
@property double deadline;
- (void)tick:(NSTimer *)timer;
@end

@implementation FileEntryDriver
- (void)tick:(NSTimer *)timer
{
    if ([NSDate timeIntervalSinceReferenceDate] > _deadline) {
        _timedOut = YES;
        [NSApp abortModal];
        [_panel close];
        [timer invalidate];
    } else if (_entered && NSApp.modalWindow != nil && NSApp.modalWindow != _panel && !_prompted) {
        assert(_overwriteChoice != nil);
        NSButton *button = buttonWithTitle(NSApp.modalWindow.contentView, _overwriteChoice);
        assert(button != nil);
        _prompted = YES;
        _declined = [_overwriteChoice isEqualToString:@"Cancel"];
        [button performClick:nil];
    } else if (_declined && !_cancelled && _panel.visible && NSApp.modalWindow == nil) {
        _cancelled = YES;
        NSButton *button = buttonWithTitle(_panel.contentView, @"Cancel");
        assert(button != nil);
        [button performClick:nil];
    } else if (!_entered && _panel.visible && NSApp.modalWindow == nil) {
        _entered = YES;
        NSTextField *field = nameField(_panel.contentView);
        assert(field != nil);
        assert([_panel makeFirstResponder:field]);
        NSText *editor = [field currentEditor];
        assert(editor != nil);
        [(id)editor insertText:@"../escape"];
        [saveButton(_panel.contentView) performClick:nil];
        assert(_panel.visible && NSApp.modalWindow == nil && _panel.URL == nil);
        assert([_panel makeFirstResponder:field]);
        [field selectText:nil];
        editor = field.currentEditor;
        assert(editor != nil);
        [(id)editor insertText:_name];
        capture(_panel);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (self.useReturn) {
                NSEvent *event = [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint
                    modifierFlags:0 timestamp:0 windowNumber:self.panel.windowNumber context:nil
                    characters:@"\r" charactersIgnoringModifiers:@"\r" isARepeat:NO keyCode:36];
                [self.panel sendEvent:event];
            } else {
                NSButton *button = saveButton(self.panel.contentView);
                assert(button != nil);
                [button performClick:nil];
            }
        });
    }
}
- (void)dealloc { [_panel release]; [_name release]; [_overwriteChoice release]; [super dealloc]; }
@end

static NSOutlineView *findOutline(NSView *view)
{
    if ([view isKindOfClass:[NSOutlineView class]])
        return (NSOutlineView *)view;
    for (NSView *child in view.subviews) {
        NSOutlineView *result = findOutline(child);
        if (result != nil)
            return result;
    }
    return nil;
}

// Double-clicks a row with mouse events, so the action sees it as the clicked row.
static void doubleClickRow(NSWindow *panel, NSOutlineView *tree, NSInteger index)
{
    NSRect cell = [tree frameOfCellAtColumn:0 row:index];
    NSPoint location = [tree convertPoint:NSMakePoint(NSMidX(cell), NSMidY(cell)) toView:nil];
    for (NSInteger clicks = 1; clicks <= 2; ++clicks) {
        NSEvent *up = [NSEvent mouseEventWithType:NSEventTypeLeftMouseUp location:location
            modifierFlags:0 timestamp:0 windowNumber:panel.windowNumber context:nil
            eventNumber:clicks clickCount:clicks pressure:0];
        NSEvent *down = [NSEvent mouseEventWithType:NSEventTypeLeftMouseDown location:location
            modifierFlags:0 timestamp:0 windowNumber:panel.windowNumber context:nil
            eventNumber:clicks clickCount:clicks pressure:1];
        [NSApp postEvent:up atStart:YES];
        [tree mouseDown:down];
        [NSApp nextEventMatchingMask:NSEventMaskLeftMouseUp untilDate:[NSDate date]
            inMode:NSEventTrackingRunLoopMode dequeue:YES];
    }
}

static void checkNavigation(void)
{
    NSFileManager *manager = [NSFileManager defaultManager];
    NSString *root = [NSTemporaryDirectory() stringByAppendingPathComponent:
        [[NSProcessInfo processInfo] globallyUniqueString]];
    NSString *child = [root stringByAppendingPathComponent:@"child"];
    assert([manager createDirectoryAtPath:child withIntermediateDirectories:YES
                              attributes:nil error:NULL]);
    NSSavePanel *panel = [NSSavePanel savePanel];
    [panel setReleasedWhenClosed:NO];
    panel.directoryURL = [NSURL fileURLWithPath:root isDirectory:YES];
    // The panel lists its folder once it is on screen, when its delegate can be asked about entries.
    [panel beginWithCompletionHandler:^(NSModalResponse response) {
        assert(response == NSModalResponseCancel);
    }];
    NSOutlineView *tree = findOutline(panel.contentView);
    assert(tree != nil && tree.numberOfRows == 1);
    assert([[[tree itemAtRow:0] path] isEqualToString:child]);
    doubleClickRow(panel, tree, 0);
    assert([panel.directoryURL.path isEqualToString:child]);
    assert(tree.numberOfRows == 0);
    // Command-Up goes to the enclosing folder; key equivalents reach the key window through the application.
    NSString *upArrow = [NSString stringWithFormat:@"%C", (unichar)NSUpArrowFunctionKey];
    [NSApp sendEvent:[NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint
        modifierFlags:NSEventModifierFlagCommand timestamp:0 windowNumber:panel.windowNumber context:nil
        characters:upArrow charactersIgnoringModifiers:upArrow isARepeat:NO keyCode:126]];
    assert([panel.directoryURL.path isEqualToString:root]);
    assert(tree.numberOfRows == 1);
    [panel close];
    assert([manager removeItemAtPath:root error:NULL]);
}

static void check(NSString *overwriteChoice, BOOL useReturn)
{
    printf("SAVE CASE return=%d overwrite=%s\n", useReturn, overwriteChoice ? overwriteChoice.UTF8String : "none");
    fflush(stdout);
    [NSApplication sharedApplication];
    NSFileManager *manager = [NSFileManager defaultManager];
    NSString *root = [NSTemporaryDirectory() stringByAppendingPathComponent:
        [[NSProcessInfo processInfo] globallyUniqueString]];
    assert([manager createDirectoryAtPath:root withIntermediateDirectories:NO
                              attributes:nil error:NULL]);
    NSString *expected = [root stringByAppendingPathComponent:@"new report.txt"];
    NSData *original = [@"Existing file\n" dataUsingEncoding:NSUTF8StringEncoding];
    if (overwriteChoice != nil)
        assert([original writeToFile:expected atomically:YES]);
    FileEntryDriver *driver = [[FileEntryDriver alloc] init];
    driver.panel = [NSSavePanel savePanel];
    [driver.panel setReleasedWhenClosed:NO];
    driver.panel.directoryURL = [NSURL fileURLWithPath:root isDirectory:YES];
    driver.panel.nameFieldStringValue = @"suggested.txt";
    [driver.panel setRequiredFileType:@"txt"];
    driver.name = useReturn ? @"new report" : @"new report.txt";
    driver.useReturn = useReturn;
    driver.overwriteChoice = overwriteChoice;
    assert(nameField(driver.panel.contentView) != nil);
    driver.deadline = [NSDate timeIntervalSinceReferenceDate] + 5;
    NSTimer *timer = [NSTimer timerWithTimeInterval:0.01 target:driver
        selector:@selector(tick:) userInfo:nil repeats:YES];
    [[NSRunLoop currentRunLoop] addTimer:timer forMode:NSDefaultRunLoopMode];
    [[NSRunLoop currentRunLoop] addTimer:timer forMode:NSModalPanelRunLoopMode];
    __block NSUInteger completions = 0;
    [driver.panel beginWithCompletionHandler:^(NSModalResponse response) {
        if ([overwriteChoice isEqualToString:@"Cancel"]) {
            assert(response == NSModalResponseCancel);
            assert(driver.panel.URL == nil);
            assert([[NSData dataWithContentsOfFile:expected] isEqualToData:original]);
            ++completions;
            return;
        }
        assert(response == NSModalResponseOK);
        assert([driver.panel.URL.path isEqualToString:expected]);
        if (overwriteChoice != nil)
            assert([[NSData dataWithContentsOfFile:expected] isEqualToData:original]);
        else
            assert(![manager fileExistsAtPath:expected]);
        NSData *payload = [@"Pomlet file-panel round trip\n" dataUsingEncoding:NSUTF8StringEncoding];
        assert([payload writeToURL:driver.panel.URL options:NSDataWritingAtomic error:NULL]);
        assert([[NSData dataWithContentsOfURL:driver.panel.URL] isEqualToData:payload]);
        ++completions;
    }];
    while (completions == 0 && [NSDate timeIntervalSinceReferenceDate] < driver.deadline + 1)
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
    [timer invalidate];
    assert(!driver.timedOut && driver.entered && completions == 1);
    assert(driver.prompted == (overwriteChoice != nil));
    assert([manager removeItemAtPath:root error:NULL]);
    [driver release];
}

int main(void)
{
    @autoreleasepool {
        [NSApplication sharedApplication];
        checkNavigation();
        check(nil, NO);
        check(nil, YES);
        check(@"Cancel", NO);
        check(@"Replace", NO);
        puts("NEW FILE SAVE PASS folder-navigation+invalid-name+field-edit+save-return+extension+overwrite-choice+write-reopen");
    }
}
