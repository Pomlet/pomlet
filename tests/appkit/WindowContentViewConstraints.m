// A content view laid out with constraints stays at the window's content rect
// when its subviews are centred in it. Microsoft AutoUpdate's notice window centres a stack view
// in such a content view; the layout moved the content view instead, out of the window.
#import <AppKit/AppKit.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

static void equalRect(NSRect actual, NSRect expected, const char *message) {
    if (fabs(actual.origin.x - expected.origin.x) < 1e-6 && fabs(actual.origin.y - expected.origin.y) < 1e-6 &&
        fabs(actual.size.width - expected.size.width) < 1e-6 && fabs(actual.size.height - expected.size.height) < 1e-6)
        return;
    fprintf(stderr, "WINDOW CONTENT VIEW FAIL %s actual=%s expected=%s\n", message,
            NSStringFromRect(actual).UTF8String, NSStringFromRect(expected).UTF8String);
    exit(21);
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 580, 696)
                styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:YES];
        NSView *content = [[NSView alloc] initWithFrame:NSZeroRect];
        content.translatesAutoresizingMaskIntoConstraints = NO;
        window.contentView = content;

        NSView *child = [[NSView alloc] initWithFrame:NSZeroRect];
        child.translatesAutoresizingMaskIntoConstraints = NO;
        [content addSubview:child];
        [NSLayoutConstraint activateConstraints:@[
            [child.widthAnchor constraintEqualToConstant:380],
            [child.heightAnchor constraintEqualToConstant:411],
            [child.centerXAnchor constraintEqualToAnchor:content.centerXAnchor],
            [child.centerYAnchor constraintEqualToAnchor:content.centerYAnchor]
        ]];
        [content.superview layoutSubtreeIfNeeded];
        equalRect(content.frame, NSMakeRect(0, 0, 580, 696), "content view keeps the content rect");
        equalRect(child.frame, NSMakeRect(100, 142.5, 380, 411), "child is centred");

        [window setContentSize:NSMakeSize(600, 700)];
        [content.superview layoutSubtreeIfNeeded];
        equalRect(content.frame, NSMakeRect(0, 0, 600, 700), "content view follows the window");
        equalRect(child.frame, NSMakeRect(110, 144.5, 380, 411), "child stays centred");
        printf("WINDOW CONTENT VIEW PASS\n");
    }
    return 0;
}
