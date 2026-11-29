#import <AppKit/AppKit.h>
#include <X11/Xlib.h>
#include <X11/keysym.h>
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>

// NSModifierFlagMapping through the window system's keyboard: X key events sent to the window, read back as NSEvents.
@interface NSWindow (ControlShortcutFixture)
- (id)platformWindow;
@end
@interface OwnedControlDisplay : NSObject
+ (id)currentDisplay;
- (Display *)display;
- (unsigned long)windowHandle;
@end

static void check(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "X11 CONTROL SHORTCUT FAIL %s\n", message);
        exit(37);
    }
}

static NSEventModifierFlags flagsOf(NSEvent *event) {
    return event.modifierFlags & NSEventModifierFlagDeviceIndependentFlagsMask;
}

static NSEvent *post(Display *display, Window target, int type, KeySym symbol, unsigned int state) {
    KeyCode (*keycode)(Display *, KeySym) = dlsym(RTLD_DEFAULT, "XKeysymToKeycode");
    Status (*send)(Display *, Window, Bool, long, XEvent *) = dlsym(RTLD_DEFAULT, "XSendEvent");
    int (*sync)(Display *, Bool) = dlsym(RTLD_DEFAULT, "XSync");
    check(keycode && send && sync, "Xlib functions exist");
    XEvent event = {0};
    event.xkey.type = type;
    event.xkey.display = display;
    event.xkey.window = target;
    event.xkey.root = DefaultRootWindow(display);
    event.xkey.keycode = keycode(display, symbol);
    event.xkey.state = state;
    event.xkey.same_screen = True;
    check(event.xkey.keycode != 0, "test key exists on keyboard");
    check(send(display, target, False, type == KeyPress ? KeyPressMask : KeyReleaseMask, &event), "key event sent");
    sync(display, False);

    NSEventMask keys = NSEventMaskKeyDown | NSEventMaskKeyUp | NSEventMaskFlagsChanged;
    NSEvent *result = [NSApp nextEventMatchingMask:keys untilDate:[NSDate dateWithTimeIntervalSinceNow:2]
                                            inMode:NSDefaultRunLoopMode dequeue:YES];
    check(result != nil, "the keyboard posts an event");
    return result;
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 200, 100)
            styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
        window.releasedWhenClosed = NO;
        [window makeKeyAndOrderFront:nil];
        OwnedControlDisplay *backend = [NSClassFromString(@"X11Display") currentDisplay];
        check(backend != nil, "X11 backend loaded");
        Display *display = [backend display];
        Window target = [[window platformWindow] windowHandle];
        while ([NSApp nextEventMatchingMask:NSEventMaskAny untilDate:[NSDate distantPast]
                                     inMode:NSDefaultRunLoopMode dequeue:YES]) {}

        NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
        [defaults setObject:@{@"LeftControl": @"Command", @"RightControl": @"Control"}
                    forKey:@"NSModifierFlagMapping"];
        NSEvent *event = post(display, target, KeyPress, XK_Control_L, 0);
        check(event.type == NSEventTypeFlagsChanged && flagsOf(event) == NSEventModifierFlagCommand,
              "left Ctrl press reports the new modifier state");
        event = post(display, target, KeyPress, XK_o, ControlMask);
        check(event.type == NSEventTypeKeyDown && flagsOf(event) == NSEventModifierFlagCommand &&
              [event.charactersIgnoringModifiers isEqual:@"o"], "Ctrl O becomes the Command O shortcut");
        (void)post(display, target, KeyRelease, XK_o, ControlMask);
        event = post(display, target, KeyPress, XK_Control_R, ControlMask);
        check(event.type == NSEventTypeFlagsChanged && flagsOf(event) ==
              (NSEventModifierFlagCommand | NSEventModifierFlagControl), "both Ctrl keys combine their mappings");
        event = post(display, target, KeyRelease, XK_Control_L, ControlMask);
        check(flagsOf(event) == NSEventModifierFlagControl, "left release preserves held right Ctrl");
        event = post(display, target, KeyPress, XK_o, ControlMask);
        check(flagsOf(event) == NSEventModifierFlagControl, "right Ctrl retains its separate mapping");
        (void)post(display, target, KeyRelease, XK_o, ControlMask);
        event = post(display, target, KeyRelease, XK_Control_R, ControlMask);
        check(event.type == NSEventTypeFlagsChanged && flagsOf(event) == 0,
              "last Ctrl release clears modifiers despite pre-release X11 state");
        event = post(display, target, KeyPress, XK_a, 0);
        check(event.type == NSEventTypeKeyDown && flagsOf(event) == 0 && [event.characters isEqual:@"a"],
              "ordinary text input remains unmodified");
        (void)post(display, target, KeyRelease, XK_a, 0);

        [defaults setObject:@{@"LeftControl": @"Control", @"RightControl": @"Command"}
                    forKey:@"NSModifierFlagMapping"];
        event = post(display, target, KeyPress, XK_Control_L, 0);
        check(flagsOf(event) == NSEventModifierFlagControl, "preference changes apply to left Ctrl");
        (void)post(display, target, KeyRelease, XK_Control_L, ControlMask);
        event = post(display, target, KeyPress, XK_Control_R, 0);
        check(flagsOf(event) == NSEventModifierFlagCommand, "preference changes apply to right Ctrl");
        (void)post(display, target, KeyRelease, XK_Control_R, ControlMask);
        event = post(display, target, KeyPress, XK_Super_L, 0);
        check(flagsOf(event) == NSEventModifierFlagCommand, "Super continues to produce Command");
        (void)post(display, target, KeyRelease, XK_Super_L, Mod4Mask);

        [defaults removeObjectForKey:@"NSModifierFlagMapping"];
        event = post(display, target, KeyPress, XK_Control_L, 0);
        check(flagsOf(event) == NSEventModifierFlagCommand, "left Ctrl is Command by default");
        (void)post(display, target, KeyRelease, XK_Control_L, ControlMask);
        [window close];
        [window release];
        puts("X11 CONTROL SHORTCUT PASS left and right mapping, releases, shortcuts and plain text");
    }
    return 0;
}
