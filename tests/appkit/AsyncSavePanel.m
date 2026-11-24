#import <AppKit/AppKit.h>
#import <dispatch/dispatch.h>
#include <assert.h>
#include <stdio.h>

static NSUInteger destroyedTokens;

@interface PanelToken : NSObject
@end
@implementation PanelToken
- (void)dealloc { ++destroyedTokens; [super dealloc]; }
@end

// The deprecated nil-parent API remains application-modal. The modern
// beginWithCompletionHandler: contract is covered by ModelessFilePanel.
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
@property NSUInteger queuedStops;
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
    } else if ([NSApp modalWindow] == _panel && _queuedStops == 0) {
        ++_queuedStops;
        dispatch_async(dispatch_get_main_queue(), ^{
            assert([NSApp modalWindow] == self.panel);
            if (self.response == NSModalResponseCancel)
                [self.panel performSelector:NSSelectorFromString(@"_cancel:") withObject:nil];
            else
                [NSApp stopModalWithCode:self.response];
        });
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
    [[NSRunLoop currentRunLoop] addTimer:timer forMode:NSDefaultRunLoopMode];
    [[NSRunLoop currentRunLoop] addTimer:timer forMode:NSModalPanelRunLoopMode];
    __block NSUInteger callbacks = 0;
    __block BOOL returned = NO;
    NSUInteger priorDeaths = destroyedTokens;
    @autoreleasepool {
        PanelToken *token = [[[PanelToken alloc] init] autorelease];
        LegacyPanelCompletion *completion = [[LegacyPanelCompletion alloc] init];
        completion.handler = ^(NSModalResponse response) {
            assert(returned);
            assert([NSThread isMainThread]);
            assert([token isKindOfClass:[PanelToken class]]);
            assert(response == expected);
            assert([NSApp modalWindow] == outer);
            assert(!stopper.panel.visible);
            ++callbacks;
        };
        [stopper.panel beginSheetForDirectory:stopper.panel.directoryURL.path file:nil
            modalForWindow:nil modalDelegate:completion
            didEndSelector:@selector(panelDidEnd:returnCode:contextInfo:) contextInfo:NULL];
        [completion release];
        returned = YES;
        assert(callbacks == 0);
    }
    assert(destroyedTokens == priorDeaths);
    while (callbacks == 0 && [NSDate timeIntervalSinceReferenceDate] < stopper.deadline + 1)
        [[NSRunLoop currentRunLoop] runMode:outer ? NSModalPanelRunLoopMode : NSDefaultRunLoopMode
                               beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
    [timer invalidate];
    assert(!stopper.timedOut);
    assert(callbacks == 1 && stopper.queuedStops == 1);
    while (destroyedTokens == priorDeaths && [NSDate timeIntervalSinceReferenceDate] < stopper.deadline + 1)
        [[NSRunLoop currentRunLoop] runMode:outer ? NSModalPanelRunLoopMode : NSDefaultRunLoopMode
                               beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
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
        puts("LEGACY ASYNC SAVE PANEL PASS nonblocking+main-queue+response-width+ownership+cleanup");
    }
}
