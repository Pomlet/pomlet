#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

@interface ConfirmationCancelDriver : NSObject
@property(assign) NSSavePanel *panel;
@property(assign) NSWindow *outer;
@property BOOL closePanel;
@property BOOL sent;
@property BOOL timedOut;
@property BOOL nestedModal;
@property BOOL closeParent;
@property BOOL endParentSheet;
@property NSTimeInterval deadline;
@end
@implementation ConfirmationCancelDriver
- (void)tick:(NSTimer *)timer
{
    if ([NSDate timeIntervalSinceReferenceDate] > _deadline) {
        _timedOut = YES;
        [NSApp abortModal];
        [timer invalidate];
    } else if (!_sent && NSApp.modalWindow != nil &&
               NSApp.modalWindow != _panel && NSApp.modalWindow != _outer) {
        _sent = YES;
        NSWindow *other = nil;
        NSModalSession nestedSession = nil;
        if (_nestedModal) {
            other = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 120, 80)
                styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
            [other setReleasedWhenClosed:NO];
            nestedSession = [NSApp beginModalSessionForWindow:other];
        }
        if (_closeParent)
            [_outer close];
        else if (_endParentSheet)
            [_outer endSheet:_panel returnCode:NSModalResponseCancel];
        else if (_closePanel)
            [_panel close];
        else
            [_panel cancel:nil];
        if (nestedSession != nil) {
            assert(NSApp.modalWindow == other);
            assert([NSApp runModalSession:nestedSession] == NSRunContinuesResponse);
            [NSApp endModalSession:nestedSession];
            [other close];
            [other release];
        }
    }
}
@end

static NSWindow *window(void)
{
    NSWindow *result = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 600, 500)
        styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    [result setReleasedWhenClosed:NO];
    return result;
}

static void check(NSString *root, NSUInteger mode, BOOL mismatch, BOOL closePanel, BOOL reopen, BOOL nested)
{
    fprintf(stderr, "CONFIRMATION CASE mode=%lu mismatch=%d close=%d reopen=%d nested=%d\n",
        (unsigned long)mode, mismatch, closePanel, reopen, nested);
    NSWindow *parent = window();
    [parent makeKeyAndOrderFront:nil];
    NSModalSession outerSession = mode == 3 ? [NSApp beginModalSessionForWindow:parent] : nil;
    NSSavePanel *panel = [NSSavePanel savePanel];
    [panel setReleasedWhenClosed:NO];
    [panel setDirectoryURL:[NSURL fileURLWithPath:root isDirectory:YES]];
    [panel setAllowedFileTypes:mismatch ? @[@"docx"] : @[@"txt"]];
    [panel setNameFieldStringValue:@"existing.txt"];
    __block NSUInteger callbacks = 0;
    NSModalSession panelSession = nil;
    void (^completion)(NSModalResponse) = ^(NSModalResponse response) {
        fprintf(stderr, "CONFIRMATION CALLBACK response=%ld emptyURL=%d\n",
            (long)response, panel.URL == nil);
        assert(response == NSModalResponseCancel && panel.URL == nil);
        ++callbacks;
        if (reopen) {
            [panel setAllowedFileTypes:@[@"txt"]];
            [panel setNameFieldStringValue:@"fresh.txt"];
            [panel beginWithCompletionHandler:^(NSModalResponse next) {
                assert(next == NSModalResponseOK);
                ++callbacks;
            }];
        }
    };
    if (mode >= 4)
        [parent beginSheet:panel completionHandler:completion];
    else if (mode == 1)
        [panel beginSheetModalForWindow:parent completionHandler:completion];
    else if (mode == 2)
        panelSession = [NSApp beginModalSessionForWindow:panel];
    else
        [panel beginWithCompletionHandler:completion];

    ConfirmationCancelDriver *driver = [[ConfirmationCancelDriver alloc] init];
    driver.panel = panel;
    driver.outer = parent;
    driver.closePanel = closePanel;
    driver.nestedModal = nested;
    driver.closeParent = mode == 4;
    driver.endParentSheet = mode == 5;
    driver.deadline = [NSDate timeIntervalSinceReferenceDate] + 3;
    NSTimer *timer = [NSTimer timerWithTimeInterval:0.01 target:driver
        selector:@selector(tick:) userInfo:nil repeats:YES];
    [[NSRunLoop currentRunLoop] addTimer:timer forMode:NSModalPanelRunLoopMode];
    [panel ok:nil];
    [timer invalidate];
    assert(driver.sent && !driver.timedOut && panel.URL == nil);
    if (panelSession != nil) {
        assert(NSApp.modalWindow == panel);
        assert([NSApp runModalSession:panelSession] == NSModalResponseCancel);
        [NSApp endModalSession:panelSession];
        [panel close];
    } else {
        assert(callbacks == 1 && parent.attachedSheet == nil);
    }
    assert(NSApp.modalWindow == (outerSession != nil ? parent : nil));
    if (outerSession != nil) {
        assert([NSApp runModalSession:outerSession] == NSRunContinuesResponse);
        [NSApp endModalSession:outerSession];
    }
    if (reopen) {
        assert(panel.visible && [panel.nameFieldStringValue isEqualToString:@"fresh.txt"]);
        [panel ok:nil];
        assert(callbacks == 2 && !panel.visible);
        assert([panel.URL.lastPathComponent isEqualToString:@"fresh.txt"]);
    } else {
        assert(!panel.visible);
    }
    assert([[NSString stringWithContentsOfFile:[root stringByAppendingPathComponent:@"existing.txt"]
        encoding:NSUTF8StringEncoding error:NULL] isEqualToString:@"original"]);
    [driver release];
    [panel close];
    [parent close];
    [parent release];
}

int main(void)
{
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSString *root = [NSTemporaryDirectory() stringByAppendingPathComponent:
            [[NSProcessInfo processInfo] globallyUniqueString]];
        assert([[NSFileManager defaultManager] createDirectoryAtPath:root
            withIntermediateDirectories:YES attributes:nil error:NULL]);
        assert([@"original" writeToFile:[root stringByAppendingPathComponent:@"existing.txt"]
            atomically:YES encoding:NSUTF8StringEncoding error:NULL]);
        for (NSUInteger mode = 0; mode < 4; ++mode)
            for (NSUInteger mismatch = 0; mismatch < 2; ++mismatch)
                for (NSUInteger closePanel = 0; closePanel < 2; ++closePanel)
                    check(root, mode, mismatch, closePanel, NO, NO);
        check(root, 0, NO, YES, YES, NO);
        check(root, 0, YES, NO, YES, NO);
        for (NSUInteger mode = 0; mode < 4; ++mode)
            for (NSUInteger mismatch = 0; mismatch < 2; ++mismatch)
                check(root, mode, mismatch, NO, NO, YES);
        for (NSUInteger mode = 4; mode < 6; ++mode)
            for (NSUInteger mismatch = 0; mismatch < 2; ++mismatch)
                check(root, mode, mismatch, NO, NO, NO);
        assert([[NSFileManager defaultManager] removeItemAtPath:root error:NULL]);
        puts("FILE PANEL CONFIRMATION CANCEL PASS overwrite+extension+close+cancel+modeless+sheet+modal+outer+reopen");
    }
}
