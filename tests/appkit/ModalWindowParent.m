// Guest test: on Wayland, the window of an application modal session is a toplevel related to another
// window of the application (xdg_toplevel.set_parent), so the compositor keeps it in front of the
// windows whose clicks AppKit discards while the session runs. A titled window of the normal level
// that can become key and main, as an ordinary dialog is, gets:
//  - the main window as its parent while its session runs, although it is itself key and main;
//  - no parent once its session ended;
//  - the first window ordered front after it, when it was shown with no other window visible.
// Needs DARLING_APPKIT_BACKEND=wayland and a compositor. Prints CHECK lines and RESULT.
#import <AppKit/AppKit.h>
#include <stdio.h>
#include <stdlib.h>

@interface NSWindow (ModalWindowParentFixture)
- (id) platformWindow;
@end
@interface NSObject (ModalWindowParentPlatformFixture)
- (BOOL) isMapped;
- (id) levelParent;
@end

static unsigned checks, failures;
static void expect(BOOL ok, const char *label) {
    ++checks;
    if (!ok)
        ++failures;
    printf("CHECK %s %s\n", ok ? "PASS" : "FAIL", label);
    fflush(stdout);
}

static NSWindow *make(NSString *title, NSRect frame) {
    NSUInteger mask = NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskResizable;
    NSWindow *window = [[NSWindow alloc] initWithContentRect: frame styleMask: mask backing: NSBackingStoreBuffered
                                                       defer: NO];
    [window setTitle: title];
    [window setReleasedWhenClosed: NO];
    return window;
}

// Runs the session, or the event loop without one, until the window is mapped, then a little longer
// for the compositor's replies.
static void settle(NSModalSession session, NSWindow *window) {
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow: 15];
    NSDate *after = nil;
    while ([deadline timeIntervalSinceNow] > 0 && (after == nil || [after timeIntervalSinceNow] > 0)) {
        if (after == nil && [[window platformWindow] isMapped])
            after = [NSDate dateWithTimeIntervalSinceNow: 0.5];
        if (session != NULL)
            [NSApp runModalSession: session];
        NSEvent *event = [NSApp nextEventMatchingMask: NSEventMaskAny
                                            untilDate: [NSDate dateWithTimeIntervalSinceNow: 0.05]
                                               inMode: NSDefaultRunLoopMode
                                              dequeue: YES];
        if (event != nil)
            [NSApp sendEvent: event];
    }
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy: NSApplicationActivationPolicyRegular];
        [NSApp activateIgnoringOtherApps: YES];

        NSWindow *main = make(@"Modal parent main", NSMakeRect(100, 300, 600, 400));
        [main makeKeyAndOrderFront: nil];
        settle(NULL, main);
        expect([[main platformWindow] isMapped], "the main window is shown");

        NSWindow *dialog = make(@"Modal parent dialog", NSMakeRect(250, 400, 300, 200));
        NSModalSession session = [NSApp beginModalSessionForWindow: dialog];
        settle(session, dialog);
        expect([NSApp keyWindow] == dialog, "the modal window is the key window");
        expect([[dialog platformWindow] levelParent] == [main platformWindow],
               "while its session runs, the modal window is related to the main window");
        [NSApp endModalSession: session];
        expect([[dialog platformWindow] levelParent] == nil, "once its session ended, the relation is gone");
        [dialog orderOut: nil];
        [main orderOut: nil];

        NSWindow *early = make(@"Modal parent early", NSMakeRect(300, 450, 250, 150));
        session = [NSApp beginModalSessionForWindow: early];
        settle(session, early);
        expect([[early platformWindow] levelParent] == nil, "a modal window shown alone has no parent");
        NSWindow *late = make(@"Modal parent late", NSMakeRect(700, 300, 400, 300));
        [late orderFront: nil];
        settle(session, late);
        expect([[early platformWindow] levelParent] == [late platformWindow],
               "the window ordered front after it becomes its parent");
        [NSApp endModalSession: session];

        printf("RESULT checks=%u failures=%u\n", checks, failures);
        fflush(stdout);
        return failures ? 1 : 0;
    }
}
