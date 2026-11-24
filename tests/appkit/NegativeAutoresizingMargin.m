#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 300, 200)
            styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:YES];
        window.releasedWhenClosed = NO;
        NSView *root = window.contentView;
        NSView *manual = [[NSView alloc] initWithFrame:NSMakeRect(10, -3, 50, 20)];
        manual.autoresizingMask = NSViewMinYMargin;
        NSView *pane = [[NSView alloc] initWithFrame:NSZeroRect];
        pane.translatesAutoresizingMaskIntoConstraints = NO;
        [root addSubview:manual];
        [root addSubview:pane];
        [NSLayoutConstraint activateConstraints:@[
            [manual.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:10],
            [pane.leadingAnchor constraintEqualToAnchor:root.leadingAnchor],
            [pane.topAnchor constraintEqualToAnchor:root.topAnchor],
            [pane.widthAnchor constraintEqualToConstant:100],
            [pane.heightAnchor constraintEqualToConstant:40]
        ]];
        [window layoutIfNeeded];
        assert(NSEqualSizes(pane.frame.size, NSMakeSize(100, 40)));
        assert(manual.frame.origin.y == -3);
        [window setContentSize:NSMakeSize(300, 220)];
        [window layoutIfNeeded];
        assert(manual.frame.origin.y == 17);
        assert(NSEqualSizes(manual.frame.size, NSMakeSize(50, 20)));
        [window close];
        [window release];
        [manual release];
        [pane release];
        puts("NEGATIVE AUTORESIZING MARGIN PASS single flexible margin and resize preserve layout");
    }
}
