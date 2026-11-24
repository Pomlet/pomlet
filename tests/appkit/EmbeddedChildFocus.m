#import <AppKit/AppKit.h>
#include <X11/Xlib.h>
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>

@interface NSWindow (EmbeddedFocus)
- (id)platformWindow;
- (id)_createSubWindowWithFrame:(CGRect)frame;
@end
@interface NSObject (EmbeddedFocus)
+ (id)currentDisplay;
- (unsigned long)windowHandle;
- (void *)nativeWindow;
- (void)hide;
- (void)show;
@end

@interface EmbeddedDisplay : NSObject
- (Display *)display;
@end

static void checkFocus(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "FAIL embedded child focus: %s\n", message);
        exit(1);
    }
}

static void pump(NSTimeInterval duration) {
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:duration];
    while (deadline.timeIntervalSinceNow > 0) {
        NSEvent *event = [NSApp nextEventMatchingMask:NSAnyEventMask
            untilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]
            inMode:NSDefaultRunLoopMode dequeue:YES];
        if (event) [NSApp sendEvent:event];
    }
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 360, 180)
            styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
        [window setReleasedWhenClosed:NO];
        NSTextView *editor = [[NSTextView alloc] initWithFrame:NSMakeRect(10, 10, 340, 160)];
        [window.contentView addSubview:editor];
        [window makeKeyAndOrderFront:nil];
        checkFocus([window makeFirstResponder:editor], "initial first responder");
        Display *(*openDisplay)(const char *) = dlsym(RTLD_DEFAULT, "XOpenDisplay");
        int (*closeDisplay)(Display *) = dlsym(RTLD_DEFAULT, "XCloseDisplay");
        Window (*create)(Display *, Window, int, int, unsigned, unsigned, unsigned, unsigned long, unsigned long) =
            dlsym(RTLD_DEFAULT, "XCreateSimpleWindow");
        int (*map)(Display *, Window) = dlsym(RTLD_DEFAULT, "XMapWindow");
        int (*change)(Display *, Window, unsigned long, XSetWindowAttributes *) =
            dlsym(RTLD_DEFAULT, "XChangeWindowAttributes");
        int (*focus)(Display *, Window, int, Time) = dlsym(RTLD_DEFAULT, "XSetInputFocus");
        int (*getFocus)(Display *, Window *, int *) = dlsym(RTLD_DEFAULT, "XGetInputFocus");
        int (*sync)(Display *, Bool) = dlsym(RTLD_DEFAULT, "XSync");
        int (*destroy)(Display *, Window) = dlsym(RTLD_DEFAULT, "XDestroyWindow");
        checkFocus(openDisplay && closeDisplay && create && map && change && focus && getFocus && sync && destroy,
            "X11 entry points");
        Display *display = [(EmbeddedDisplay *)[NSClassFromString(@"X11Display") currentDisplay] display];
        Display *foreign = openDisplay(NULL);
        Window outer = [[window platformWindow] windowHandle];
        checkFocus(display && foreign && outer, "owned displays and parent");
        focus(display, outer, RevertToParent, CurrentTime);
        sync(display, False);
        pump(0.2);
        checkFocus([NSApp isActive] && NSApp.keyWindow == window, "initial activation");

        __block NSUInteger activated = 0, deactivated = 0;
        NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
        id active = [center addObserverForName:NSApplicationDidBecomeActiveNotification object:NSApp
            queue:nil usingBlock:^(NSNotification *note) { ++activated; }];
        id inactive = [center addObserverForName:NSApplicationDidResignActiveNotification object:NSApp
            queue:nil usingBlock:^(NSNotification *note) { ++deactivated; }];
        // The bridge places a separate GTK client's surface inside a Cocoa subwindow.
        id anchorSurface;
        @autoreleasepool {
            anchorSurface = [[window _createSubWindowWithFrame:NSMakeRect(10, 10, 120, 100)] retain];
        }
        Window anchor = (Window)[anchorSurface nativeWindow];
        sync(display, False);
        Window child = create(foreign, anchor, 0, 0, 100, 80, 0, 0, 0);
        // Native surfaces map independently of any parent's redirect mask.
        XSetWindowAttributes attributes = { .override_redirect = True };
        change(foreign, child, CWOverrideRedirect, &attributes);
        map(foreign, child);
        focus(foreign, child, RevertToParent, CurrentTime);
        sync(foreign, False);
        pump(0.2);
        checkFocus([NSApp isActive] && NSApp.keyWindow == window && window.firstResponder == editor,
            "embedded child must keep its Cocoa parent active");
        checkFocus(!activated && !deactivated, "no application transition inside the parent");
        focus(foreign, outer, RevertToParent, CurrentTime);
        sync(foreign, False);
        pump(0.2);
        checkFocus([NSApp isActive] && !activated && !deactivated, "return to parent without activation churn");

        Window other = create(foreign, DefaultRootWindow(foreign), 400, 0, 100, 80, 0, 0, 0);
        map(foreign, other);
        focus(foreign, other, RevertToParent, CurrentTime);
        sync(foreign, False);
        pump(0.2);
        checkFocus(![NSApp isActive] && deactivated == 1, "external window still deactivates Cocoa");
        focus(foreign, child, RevertToParent, CurrentTime);
        sync(foreign, False);
        pump(0.2);
        Window actual; int mode;
        getFocus(foreign, &actual, &mode);
        checkFocus([NSApp isActive] && NSApp.keyWindow == window && activated == 1 && actual == child,
            "external return activates parent without stealing child focus");
        destroy(foreign, child);
        sync(foreign, False);
        pump(0.2);
        getFocus(foreign, &actual, &mode);
        checkFocus([NSApp isActive] && actual == anchor && activated == 1 && deactivated == 1 &&
            window.firstResponder == editor, "browser close restores Cocoa subwindow without deactivation");
        [anchorSurface release];
        sync(display, False);
        pump(0.2);
        getFocus(foreign, &actual, &mode);
        checkFocus([NSApp isActive] && actual == outer && activated == 1 && deactivated == 1,
            "subwindow close restores Cocoa window without deactivation");

        focus(foreign, other, RevertToParent, CurrentTime);
        sync(foreign, False);
        pump(0.2);
        checkFocus(![NSApp isActive] && deactivated == 2, "external departure after child close");
        focus(foreign, outer, RevertToParent, CurrentTime);
        sync(foreign, False);
        pump(0.2);
        checkFocus([NSApp isActive] && NSApp.keyWindow == window && activated == 2 &&
            window.firstResponder == editor, "direct parent return still activates Cocoa");

        @autoreleasepool {
            anchorSurface = [[window _createSubWindowWithFrame:NSMakeRect(10, 10, 120, 100)] retain];
        }
        anchor = (Window)[anchorSurface nativeWindow];
        sync(display, False);
        focus(foreign, anchor, RevertToNone, CurrentTime);
        sync(foreign, False);
        pump(0.2);
        [anchorSurface hide];
        sync(display, False);
        pump(0.2);
        getFocus(foreign, &actual, &mode);
        checkFocus([NSApp isActive] && actual == outer && activated == 2 && deactivated == 2,
            "hiding focused subwindow restores parent");
        [anchorSurface show];
        sync(display, False);
        focus(foreign, other, RevertToParent, CurrentTime);
        sync(foreign, False);
        pump(0.2);
        [anchorSurface hide];
        [anchorSurface release];
        sync(display, False);
        pump(0.2);
        getFocus(foreign, &actual, &mode);
        checkFocus(![NSApp isActive] && actual == other && activated == 2 && deactivated == 3,
            "unfocused subwindow cleanup must not steal external focus");

        [center removeObserver:active];
        [center removeObserver:inactive];
        destroy(foreign, other);
        closeDisplay(foreign);
        [editor release];
        [window close];
        [window release];
        puts("Embedded child focus: active=1 stable=1 externalTransitions=1 restored=1");
        return 0;
    }
}
