#import <AppKit/AppKit.h>
#include <stdio.h>
#include <stdlib.h>

@interface LabelClickParent : NSView
@property unsigned clicks;
@end
@implementation LabelClickParent
- (BOOL)acceptsFirstResponder { return YES; }
- (void)mouseDown:(NSEvent *)event { self.clicks++; }
@end

static void check(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "LABEL CLICK FAIL %s\n", message);
        exit(33);
    }
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        LabelClickParent *parent = [[LabelClickParent alloc] initWithFrame:NSMakeRect(0, 0, 200, 60)];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:parent.frame
                styleMask:0 backing:NSBackingStoreBuffered defer:YES];
        window.releasedWhenClosed = NO;
        window.contentView = parent;
        NSTextField *label = [[NSTextField alloc] initWithFrame:NSMakeRect(10, 10, 180, 20)];
        label.editable = NO;
        label.selectable = NO;
        label.bezeled = NO;
        label.drawsBackground = NO;
        label.stringValue = @"Clickable parent label";
        [parent addSubview:label];
        check([window makeFirstResponder:parent], "parent can hold keyboard focus");

        NSPoint point = [label convertPoint:NSMakePoint(20, 10) toView:nil];
        NSEvent *down = [NSEvent mouseEventWithType:NSEventTypeLeftMouseDown
                location:point modifierFlags:0 timestamp:0 windowNumber:0 context:nil
                eventNumber:1 clickCount:1 pressure:1];
        NSEvent *up = [NSEvent mouseEventWithType:NSEventTypeLeftMouseUp
                location:point modifierFlags:0 timestamp:0 windowNumber:0 context:nil
                eventNumber:2 clickCount:1 pressure:0];
        [NSApp postEvent:up atStart:YES];
        [window sendEvent:down];
        check(parent.clicks == 1, "static label forwards the click exactly once");
        check(window.firstResponder == parent, "static label does not steal keyboard focus");
        check(!label.acceptsFirstResponder, "static label cannot become first responder");
        (void)[NSApp nextEventMatchingMask:NSEventMaskLeftMouseUp untilDate:[NSDate distantPast]
                inMode:NSDefaultRunLoopMode dequeue:YES];

        label.selectable = YES;
        // A selectable field takes the keys only when pressed (macOS 10.14.4 and 26.7.3, appkit-textfield-label-mouse-down.m).
        check(!label.acceptsFirstResponder, "selectable text waits for a press before taking the keys");
        label.selectable = NO;
        label.editable = YES;
        check(label.acceptsFirstResponder, "editable text retains keyboard focus support");
        label.enabled = NO;
        check(!label.acceptsFirstResponder, "disabled text cannot become first responder");
        label.enabled = YES;
        label.refusesFirstResponder = YES;
        check(!label.acceptsFirstResponder, "explicit refusal still applies");

        [window close];
        [window release];
        [label release];
        [parent release];
        puts("LABEL CLICK PASS parent click delivery and keyboard focus eligibility");
    }
    return 0;
}
