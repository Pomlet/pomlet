// Guest test: an NSPopover shown from a view of a titled window is, on Wayland, a popup of that
// window placed by the client (so the compositor neither centres it nor lists it), not a toplevel.
// Its window is a borderless panel above the main menu level (DarlingWindowPresentation.h).
// Needs DARLING_APPKIT_BACKEND=wayland and a compositor. Prints CHECK lines and RESULT.
#import <AppKit/AppKit.h>
#include <stdio.h>
#include <stdlib.h>

@interface NSWindow (PopoverWaylandFixture)
- (id) platformWindow;
@end
@interface NSObject (PopoverWaylandPlatformFixture)
- (BOOL) isMapped;
- (BOOL) isPopup;
- (id) popupParent;
@end

static unsigned checks, failures;
static void expect(BOOL ok, const char *label) {
    ++checks;
    if (!ok)
        ++failures;
    printf("CHECK %s %s\n", ok ? "PASS" : "FAIL", label);
    fflush(stdout);
}

@interface Driver : NSObject {
@public
    NSWindow *main;
    NSButton *anchor;
    NSPopover *popover;
}
- (void) step: (NSTimer *) timer;
@end

@implementation Driver
- (void) step: (NSTimer *) timer {
    static int stage;
    static NSTimeInterval since;
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (!since)
        since = now;
    BOOL timedOut = now - since > 15;
    id mainPlatform = [main platformWindow];
    NSWindow *popoverWindow = [[[popover contentViewController] view] window];
    id popoverPlatform = [popoverWindow platformWindow];

    switch (stage) {
    case 0:
        if (![mainPlatform isMapped] && !timedOut)
            return;
        expect([mainPlatform isMapped], "the titled window is shown");
        [popover showRelativeToRect: [anchor bounds] ofView: anchor preferredEdge: NSMinYEdge];
        stage = 1;
        since = 0;
        break;
    case 1:
        if (![popoverPlatform isMapped] && !timedOut)
            return;
        expect([popover isShown] && popoverWindow != nil, "the popover is shown in a window");
        expect([popoverPlatform isMapped] && [popoverPlatform isPopup], "its window is a popup");
        expect([popoverPlatform popupParent] == mainPlatform, "a popup of the window it was shown from");
        [popover close];
        stage = 2;
        since = 0;
        break;
    default:
        printf("RESULT checks=%u failures=%u\n", checks, failures);
        fflush(stdout);
        exit(failures ? 1 : 0);
    }
}
@end

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        [NSApp activateIgnoringOtherApps: YES];
        Driver *driver = [Driver new];
        driver->main = [[NSWindow alloc] initWithContentRect: NSMakeRect(100, 100, 400, 300)
                                                   styleMask: NSWindowStyleMaskTitled
                                                     backing: NSBackingStoreBuffered
                                                       defer: NO];
        [driver->main setReleasedWhenClosed: NO];
        [driver->main setTitle: @"Popover fixture"];
        driver->anchor = [[NSButton alloc] initWithFrame: NSMakeRect(20, 200, 120, 30)];
        [[driver->main contentView] addSubview: driver->anchor];

        NSViewController *content = [NSViewController new];
        [content setView: [[NSView alloc] initWithFrame: NSMakeRect(0, 0, 150, 80)]];
        driver->popover = [NSPopover new];
        [driver->popover setContentViewController: content];
        [driver->popover setContentSize: NSMakeSize(150, 80)];

        [driver->main makeKeyAndOrderFront: nil];
        [NSTimer scheduledTimerWithTimeInterval: .1 target: driver selector: @selector(step:)
                                       userInfo: nil repeats: YES];
        [NSApp run];
    }
    return 0;
}
