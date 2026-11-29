#import <AppKit/AppKit.h>
#include <X11/Xlib.h>
#include <assert.h>
#include <dlfcn.h>
#include <stdio.h>

// The window system's pointer: X button, motion and wheel events sent to a window, read back as NSEvents.
@interface NSWindow (MouseButtonsFixture)
- (id)platformWindow;
@end
@interface NSObject (MouseButtonsBackend)
+ (id)currentDisplay;
- (unsigned long)windowHandle;
@end
@interface MouseButtonsDisplay : NSObject
- (Display *)display;
@end

static Display *display;
static Window target;

static void sendPointer(int type, unsigned int button, unsigned int state) {
    Status (*sendEvent)(Display *, Window, Bool, long, XEvent *) = dlsym(RTLD_DEFAULT, "XSendEvent");
    int (*sync)(Display *, Bool) = dlsym(RTLD_DEFAULT, "XSync");
    assert(sendEvent && sync);
    XEvent event = {0};
    event.type = type;
    if (type == MotionNotify) {
        event.xmotion.display = display;
        event.xmotion.window = target;
        event.xmotion.root = DefaultRootWindow(display);
        event.xmotion.x = event.xmotion.y = event.xmotion.x_root = event.xmotion.y_root = 12;
        event.xmotion.state = state;
        event.xmotion.same_screen = True;
    } else {
        event.xbutton.display = display;
        event.xbutton.window = target;
        event.xbutton.root = DefaultRootWindow(display);
        event.xbutton.x = event.xbutton.y = event.xbutton.x_root = event.xbutton.y_root = 10;
        event.xbutton.button = button;
        event.xbutton.state = state;
        event.xbutton.same_screen = True;
    }
    long mask = type == ButtonPress ? ButtonPressMask : type == ButtonRelease ? ButtonReleaseMask : PointerMotionMask | ButtonMotionMask;
    assert(sendEvent(display, target, False, mask, &event));
    sync(display, False);
}

static NSEvent *next(NSTimeInterval wait) {
    NSEventMask pointer = NSEventMaskAny & ~(NSEventMaskMouseMoved | NSEventMaskMouseEntered | NSEventMaskMouseExited |
                                             NSEventMaskAppKitDefined | NSEventMaskSystemDefined | NSEventMaskPeriodic);
    return [NSApp nextEventMatchingMask:pointer untilDate:[NSDate dateWithTimeIntervalSinceNow:wait]
                                 inMode:NSDefaultRunLoopMode dequeue:YES];
}

static void expect(NSEventType type, NSInteger button) {
    NSEvent *event = next(2);
    assert(event != nil);
    fprintf(stderr, "event=%lu/%lu button=%ld/%ld\n", event.type, type, event.buttonNumber, button);
    assert(event.type == type && event.buttonNumber == button);
}

int main(void) { @autoreleasepool {
    [NSApplication sharedApplication];
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 100, 100)
            styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed = NO;
    [window makeKeyAndOrderFront:nil];
    display = [(MouseButtonsDisplay *)[NSClassFromString(@"X11Display") currentDisplay] display];
    target = [[window platformWindow] windowHandle];
    assert(display && target);
    while (next(0.2)) {}

    const unsigned buttons[] = {Button1, Button3, Button2};
    const unsigned states[] = {Button1Mask, Button3Mask, Button2Mask};
    const NSEventType down[] = {NSEventTypeLeftMouseDown, NSEventTypeRightMouseDown, NSEventTypeOtherMouseDown};
    const NSEventType drag[] = {NSEventTypeLeftMouseDragged, NSEventTypeRightMouseDragged, NSEventTypeOtherMouseDragged};
    const NSEventType up[] = {NSEventTypeLeftMouseUp, NSEventTypeRightMouseUp, NSEventTypeOtherMouseUp};
    for (unsigned index = 0; index < 3; index++) {
        sendPointer(ButtonPress, buttons[index], 0);
        expect(down[index], index);
        sendPointer(MotionNotify, 0, states[index]);
        expect(drag[index], index);
        sendPointer(ButtonRelease, buttons[index], states[index]);
        expect(up[index], index);
    }

    // A wheel button press is one notch; its release is no event.
    const unsigned scrollButtons[] = {Button4, Button5, 6, 7};
    const int scrollX[] = {0, 0, 1, -1};
    const int scrollY[] = {1, -1, 0, 0};
    for (unsigned index = 0; index < 4; index++) {
        sendPointer(ButtonPress, scrollButtons[index], 0);
        NSEvent *scroll = next(2);
        fprintf(stderr, "scroll=%lu delta=%g,%g\n", scroll.type, scroll.deltaX, scroll.deltaY);
        assert(scroll.type == NSEventTypeScrollWheel);
        assert((scroll.deltaX > 0) - (scroll.deltaX < 0) == scrollX[index]);
        assert((scroll.deltaY > 0) - (scroll.deltaY < 0) == scrollY[index]);
        sendPointer(ButtonRelease, scrollButtons[index], 0);
        assert(next(0.2) == nil);
    }
    [window close];
    [window release];
    puts("PASS X11 mouse buttons and vertical/horizontal wheel events");
} }
