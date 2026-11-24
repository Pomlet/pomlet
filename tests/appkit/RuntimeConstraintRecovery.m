#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 400, 200)
            styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:YES];
        window.releasedWhenClosed = NO;
        NSView *root = window.contentView;
        NSView *pane = [[NSView alloc] initWithFrame:NSZeroRect];
        NSView *manual = [[NSView alloc] initWithFrame:NSZeroRect];
        NSView *button = [[NSView alloc] initWithFrame:NSZeroRect];
        pane.translatesAutoresizingMaskIntoConstraints = NO;
        button.translatesAutoresizingMaskIntoConstraints = NO;
        [root addSubview:pane];
        [root addSubview:manual];
        [manual addSubview:button];
        NSLayoutConstraint *minimum = [button.heightAnchor constraintGreaterThanOrEqualToConstant:24];
        [NSLayoutConstraint activateConstraints:@[
            [pane.leadingAnchor constraintEqualToAnchor:root.leadingAnchor],
            [pane.topAnchor constraintEqualToAnchor:root.topAnchor],
            [pane.widthAnchor constraintEqualToConstant:100],
            [pane.heightAnchor constraintEqualToConstant:40],
            [button.topAnchor constraintEqualToAnchor:manual.topAnchor],
            [button.bottomAnchor constraintEqualToAnchor:manual.bottomAnchor],
            minimum
        ]];
        [window layoutIfNeeded];
        assert(NSEqualSizes(pane.frame.size, NSMakeSize(100, 40)));
        assert(minimum.active && minimum.priority == 1000 && minimum.constant == 24);
        [manual setFrameSize:NSMakeSize(100, 30)];
        [window layoutIfNeeded];
        assert(button.frame.size.height == 30);
        assert(minimum.active && minimum.priority == 1000);
        [window close];
        [window release];
        [pane release];
        [manual release];
        [button release];
    }
    puts("RUNTIME CONSTRAINT RECOVERY PASS unrelated layout, metadata preservation and recovery after resize");
}
