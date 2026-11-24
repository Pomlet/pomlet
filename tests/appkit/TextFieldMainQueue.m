#import <AppKit/AppKit.h>
#import <dispatch/dispatch.h>
#include <assert.h>
#include <stdio.h>

@interface ModalEntryDriver : NSObject
@property(retain) NSWindow *window;
@property(retain) NSTextField *field;
@property BOOL entered;
@property BOOL completed;
@property BOOL timedOut;
@property double deadline;
- (void)tick:(NSTimer *)timer;
@end

@implementation ModalEntryDriver
- (void)tick:(NSTimer *)timer
{
    if ([NSDate timeIntervalSinceReferenceDate] > _deadline) {
        _timedOut = YES;
        [NSApp abortModal];
        [timer invalidate];
    } else if (!_entered && NSApp.modalWindow == _window) {
        _entered = YES;
        assert([_window makeFirstResponder:_field]);
        [(id)_field.currentEditor insertText:@"modal"];
        dispatch_async(dispatch_get_main_queue(), ^{
            self.completed = YES;
            [NSApp stopModalWithCode:NSModalResponseOK];
        });
    }
}
- (void)dealloc { [_window release]; [_field release]; [super dealloc]; }
@end

int main(void)
{
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 320, 120)
            styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
        [window setReleasedWhenClosed:NO];
        NSTextField *field = [[NSTextField alloc] initWithFrame:NSMakeRect(20, 40, 280, 24)];
        field.stringValue = @"old";
        [window.contentView addSubview:field];
        [window makeKeyAndOrderFront:nil];
        assert([window makeFirstResponder:field]);
        NSText *editor = field.currentEditor;
        assert(editor != nil);
        [(id)editor insertText:@"new"];
        __block BOOL completed = NO;
        dispatch_async(dispatch_get_main_queue(), ^{ completed = YES; });
        double deadline = [NSDate timeIntervalSinceReferenceDate] + 3;
        while (!completed && [NSDate timeIntervalSinceReferenceDate] < deadline)
            [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
                beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
        assert(completed);
        assert([[editor string] isEqualToString:@"new"]);
        assert([window makeFirstResponder:window]);
        assert([field.stringValue isEqualToString:@"new"]);
        ModalEntryDriver *driver = [[ModalEntryDriver alloc] init];
        driver.window = window;
        driver.field = field;
        driver.deadline = [NSDate timeIntervalSinceReferenceDate] + 4;
        NSTimer *timer = [NSTimer timerWithTimeInterval:0.01 target:driver
            selector:@selector(tick:) userInfo:nil repeats:YES];
        [[NSRunLoop currentRunLoop] addTimer:timer forMode:NSModalPanelRunLoopMode];
        assert([NSApp runModalForWindow:window] == NSModalResponseOK);
        [timer invalidate];
        assert(driver.entered && driver.completed && !driver.timedOut);
        assert([window makeFirstResponder:window]);
        assert([field.stringValue isEqualToString:@"modal"]);
        [driver release];
        [window close];
        [field release];
        [window release];
        puts("TEXT FIELD MAIN QUEUE PASS ordinary-and-modal+edit+queued-work+commit");
    }
}
