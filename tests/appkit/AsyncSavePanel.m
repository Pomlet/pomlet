#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

static NSUInteger destroyedTokens;

@interface PanelToken : NSObject
@end
@implementation PanelToken
- (void)dealloc { ++destroyedTokens; [super dealloc]; }
@end

// The deprecated sheet method with a nil window runs a standalone modal window. didEndSelector
// is sent after the modal session ends but before the panel is dismissed, which happens on
// return from it (https://developer.apple.com/documentation/appkit/nssavepanel/beginsheetfordirectory:file:modalforwindow:modaldelegate:didendselector:contextinfo:).
// The modern beginWithCompletionHandler: contract is covered by ModelessFilePanel.
@interface LegacyPanelCompletion : NSObject
@property(copy) void (^handler)(NSModalResponse);
- (void)panelDidEnd:(NSSavePanel *)panel returnCode:(NSModalResponse)response contextInfo:(void *)context;
@end
@implementation LegacyPanelCompletion
- (void)panelDidEnd:(NSSavePanel *)panel returnCode:(NSModalResponse)response contextInfo:(void *)context
{
    _handler(response);
}
- (void)dealloc { [_handler release]; [super dealloc]; }
@end

@interface PanelStopper : NSObject
@property(retain) NSSavePanel *panel;
@property NSModalResponse response;
@property NSUInteger stops;
@property BOOL timedOut;
@property double deadline;
- (void)tick:(NSTimer *)timer;
@end

@implementation PanelStopper
- (void)tick:(NSTimer *)timer
{
    if ([NSDate timeIntervalSinceReferenceDate] > _deadline) {
        _timedOut = YES;
        [NSApp abortModal];
        [timer invalidate];
    } else if ([NSApp modalWindow] == _panel && _stops == 0) {
        ++_stops;
        if (_response == NSModalResponseCancel)
            [_panel performSelector:NSSelectorFromString(@"_cancel:") withObject:nil];
        else
            [NSApp stopModalWithCode:_response];
    }
}
- (void)dealloc { [_panel release]; [super dealloc]; }
@end

static void check(BOOL open, NSModalResponse expected, NSWindow *outer)
{
    PanelStopper *stopper = [[PanelStopper alloc] init];
    stopper.panel = open ? [NSOpenPanel openPanel] : [NSSavePanel savePanel];
    assert(stopper.panel != nil);
    [stopper.panel setReleasedWhenClosed:NO];
    stopper.response = expected;
    stopper.deadline = [NSDate timeIntervalSinceReferenceDate] + 3;
    NSTimer *timer = [NSTimer timerWithTimeInterval:0.01 target:stopper
        selector:@selector(tick:) userInfo:nil repeats:YES];
    [[NSRunLoop currentRunLoop] addTimer:timer forMode:NSModalPanelRunLoopMode];
    __block NSUInteger callbacks = 0;
    __block BOOL returned = NO;
    NSUInteger priorDeaths = destroyedTokens;
    @autoreleasepool {
        PanelToken *token = [[[PanelToken alloc] init] autorelease];
        LegacyPanelCompletion *completion = [[LegacyPanelCompletion alloc] init];
        completion.handler = ^(NSModalResponse response) {
            assert(!returned);
            assert([NSThread isMainThread]);
            assert([token isKindOfClass:[PanelToken class]]);
            assert(response == expected);
            assert([NSApp modalWindow] == outer);
            assert(stopper.panel.visible);
            ++callbacks;
        };
        [stopper.panel beginSheetForDirectory:stopper.panel.directoryURL.path file:nil
            modalForWindow:nil modalDelegate:completion
            didEndSelector:@selector(panelDidEnd:returnCode:contextInfo:) contextInfo:NULL];
        returned = YES;
        [completion release];
        assert(callbacks == 1 && stopper.stops == 1 && !stopper.timedOut);
        assert(!stopper.panel.visible);
    }
    [timer invalidate];
    assert(destroyedTokens == priorDeaths + 1);
    [stopper release];
}

int main(void)
{
    @autoreleasepool {
        [NSApplication sharedApplication];
        check(NO, NSModalResponseCancel, nil);
        check(NO, NSModalResponseOK, nil);
        check(NO, ((NSModalResponse)1 << 40) + 73, nil);
        check(NO, NSModalResponseAbort, nil);
        check(YES, NSModalResponseCancel, nil);

        NSWindow *outer = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 200, 100)
            styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
        [outer setReleasedWhenClosed:NO];
        NSModalSession session = [NSApp beginModalSessionForWindow:outer];
        check(NO, NSModalResponseCancel, outer);
        assert([NSApp modalWindow] == outer);
        [NSApp stopModal];
        [NSApp endModalSession:session];
        [outer close];
        [outer release];
        puts("LEGACY NIL-WINDOW SAVE PANEL PASS modal+did-end-before-dismiss+response-width+ownership+outer-session");
    }
}
