#import <AppKit/AppKit.h>
#include <X11/Xlib.h>
#include <assert.h>
#include <stdio.h>

@interface NSObject (OwnedMouseDispatch)
+ (id)currentDisplay;
- (void)setWindow:(id)window forID:(XID)identifier;
- (void)postXEvent:(XEvent *)event;
- (NSEvent *)pendingEventMatchingMask:(NSEventMask)mask dequeue:(BOOL)dequeue;
@end

@interface MouseWindow : NSWindow
@end
@implementation MouseWindow
- (void)platformWindowSetCursorEvent:(id)window {}
@end

@interface MousePlatform : NSObject
@property(assign) NSWindow *delegate;
@end
@implementation MousePlatform
- (NSPoint)mouseLocationOutsideOfEventStream { return NSZeroPoint; }
- (NSPoint)transformPoint:(NSPoint)point { return point; }
- (void)setLastKnownCursorPosition:(NSPoint)point {}
@end

static void expect(id display, NSEventType type, NSInteger button) {
    NSEvent *event = [display pendingEventMatchingMask:NSEventMaskAny dequeue:YES];
    assert(event != nil);
    fprintf(stderr, "event=%lu/%lu button=%ld/%ld\n", event.type, type, event.buttonNumber, button);
    assert(event.type == type && event.buttonNumber == button);
}

int main(void) { @autoreleasepool {
    [NSApplication sharedApplication];
    id display = [NSClassFromString(@"X11Display") currentDisplay];
    assert(display);
    MouseWindow *window = [[MouseWindow alloc] initWithContentRect:NSMakeRect(0,0,100,100)
            styleMask:0 backing:NSBackingStoreBuffered defer:YES];
    window.releasedWhenClosed = NO;
    MousePlatform *platform = [MousePlatform new];
    platform.delegate = window;
    const XID identifier = 0x7ffef124;
    [display setWindow:platform forID:identifier];
    while ([display pendingEventMatchingMask:NSEventMaskAny dequeue:YES]) {}

    const unsigned buttons[] = {Button1, Button3, Button2};
    const unsigned states[] = {Button1Mask, Button3Mask, Button2Mask};
    const NSEventType down[] = {NSEventTypeLeftMouseDown, NSEventTypeRightMouseDown, NSEventTypeOtherMouseDown};
    const NSEventType drag[] = {NSEventTypeLeftMouseDragged, NSEventTypeRightMouseDragged, NSEventTypeOtherMouseDragged};
    const NSEventType up[] = {NSEventTypeLeftMouseUp, NSEventTypeRightMouseUp, NSEventTypeOtherMouseUp};
    for (unsigned index = 0; index < 3; index++) {
        XEvent event = {0};
        event.xbutton.type = ButtonPress;
        event.xbutton.window = identifier;
        event.xbutton.button = buttons[index];
        event.xbutton.x = event.xbutton.y = 10;
        [display postXEvent:&event];
        expect(display, down[index], index);

        event.xmotion.type = MotionNotify;
        event.xmotion.state = states[index];
        [display postXEvent:&event];
        expect(display, drag[index], index);

        event.xbutton.type = ButtonRelease;
        event.xbutton.button = buttons[index];
        event.xbutton.state = states[index];
        [display postXEvent:&event];
        expect(display, up[index], index);
    }

    const unsigned scrollButtons[] = {Button4, Button5, 6, 7};
    const CGFloat scrollX[] = {0, 0, 1, -1};
    const CGFloat scrollY[] = {1, -1, 0, 0};
    for (unsigned index = 0; index < 4; index++) {
        XEvent event = {0};
        event.xbutton.type = ButtonPress;
        event.xbutton.window = identifier;
        event.xbutton.button = scrollButtons[index];
        [display postXEvent:&event];
        assert([display pendingEventMatchingMask:NSEventMaskAny dequeue:YES] == nil);
        event.xbutton.type = ButtonRelease;
        [display postXEvent:&event];
        NSEvent *scroll = [display pendingEventMatchingMask:NSEventMaskAny dequeue:YES];
        assert(scroll.type == NSEventTypeScrollWheel);
        assert(scroll.deltaX == scrollX[index] && scroll.deltaY == scrollY[index]);
    }
    [display setWindow:nil forID:identifier];
    [platform release];
    [window release];
    puts("PASS X11 mouse buttons and vertical/horizontal wheel events");
} }
