#import <AppKit/AppKit.h>
#include <X11/Xlib.h>
#include <X11/keysym.h>
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>

@interface NSWindow (ControlShortcutFixture)
- (id)platformWindow;
@end
@interface OwnedControlDisplay : NSObject
+ (id)currentDisplay;
- (Display *)display;
- (unsigned long)windowHandle;
- (void)postXEvent:(XEvent *)event;
- (NSEvent *)pendingEventMatchingMask:(NSEventMask)mask dequeue:(BOOL)dequeue;
- (NSEventModifierFlags)modifierFlagsForState:(unsigned int)state;
@end

static void check(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "X11 CONTROL SHORTCUT FAIL %s\n", message);
        exit(37);
    }
}

static NSEvent *post(OwnedControlDisplay *backend, NSWindow *window, int type, KeySym symbol, unsigned state) {
    KeyCode (*keycode)(Display *, KeySym) = dlsym(RTLD_DEFAULT, "XKeysymToKeycode");
    check(keycode != NULL, "X11 keycode lookup exists");
    XEvent event = {0};
    event.xkey.type = type;
    event.xkey.display = [backend display];
    event.xkey.window = [[window platformWindow] windowHandle];
    event.xkey.keycode = keycode(event.xkey.display, symbol);
    event.xkey.state = state;
    event.xkey.same_screen = True;
    check(event.xkey.keycode != 0, "test key exists on keyboard");
    [backend postXEvent:&event];
    NSEvent *result = [backend pendingEventMatchingMask:NSEventMaskAny dequeue:YES];
    check(result != nil, "backend posts a keyboard event");
    return result;
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 200, 100)
            styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
        window.releasedWhenClosed = NO;
        OwnedControlDisplay *backend = [NSClassFromString(@"X11Display") currentDisplay];
        check(backend != nil, "X11 backend loaded");
        NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
        [defaults setObject:@{@"LeftControl": @"Command", @"RightControl": @"Control"}
                    forKey:@"NSModifierFlagMapping"];
        while ([backend pendingEventMatchingMask:NSEventMaskAny dequeue:YES]) {}
        check([backend modifierFlagsForState:ControlMask] == NSEventModifierFlagCommand,
              "configured left Ctrl mapping applies to event state");
        NSEvent *event = post(backend, window, KeyPress, XK_Control_L, 0);
        check(event.type == NSEventTypeFlagsChanged && event.modifierFlags == NSEventModifierFlagCommand,
              "left Ctrl press reports the new modifier state");
        event = post(backend, window, KeyPress, XK_o, ControlMask);
        check(event.type == NSEventTypeKeyDown && event.modifierFlags == NSEventModifierFlagCommand &&
              [event.charactersIgnoringModifiers isEqual:@"o"], "Ctrl O becomes the advertised Command O shortcut");
        (void)post(backend, window, KeyRelease, XK_o, ControlMask);
        event = post(backend, window, KeyPress, XK_Control_R, ControlMask);
        check(event.type == NSEventTypeFlagsChanged && event.modifierFlags ==
              (NSEventModifierFlagCommand | NSEventModifierFlagControl), "both Ctrl keys combine their mappings");
        event = post(backend, window, KeyRelease, XK_Control_L, ControlMask);
        check(event.modifierFlags == NSEventModifierFlagControl, "left release preserves held right Ctrl");
        event = post(backend, window, KeyPress, XK_o, ControlMask);
        check(event.modifierFlags == NSEventModifierFlagControl, "right Ctrl retains its separate mapping");
        (void)post(backend, window, KeyRelease, XK_o, ControlMask);
        event = post(backend, window, KeyRelease, XK_Control_R, ControlMask);
        check(event.type == NSEventTypeFlagsChanged && event.modifierFlags == 0,
              "last Ctrl release clears modifiers despite pre-release X11 state");
        event = post(backend, window, KeyPress, XK_a, 0);
        check(event.type == NSEventTypeKeyDown && event.modifierFlags == 0 && [event.characters isEqual:@"a"],
              "ordinary text input remains unmodified");
        (void)post(backend, window, KeyRelease, XK_a, 0);
        [defaults setObject:@{@"LeftControl": @"Control", @"RightControl": @"Command"}
                    forKey:@"NSModifierFlagMapping"];
        event = post(backend, window, KeyPress, XK_Control_L, 0);
        check(event.modifierFlags == NSEventModifierFlagControl, "preference changes apply to left Ctrl");
        (void)post(backend, window, KeyRelease, XK_Control_L, ControlMask);
        event = post(backend, window, KeyPress, XK_Control_R, 0);
        check(event.modifierFlags == NSEventModifierFlagCommand, "preference changes apply to right Ctrl");
        (void)post(backend, window, KeyRelease, XK_Control_R, ControlMask);
        check([backend modifierFlagsForState:Mod4Mask] == NSEventModifierFlagCommand,
              "Super continues to produce Command");
        [window close];
        [window release];
        puts("X11 CONTROL SHORTCUT PASS left and right mapping, releases, shortcuts and plain text");
    }
    return 0;
}
