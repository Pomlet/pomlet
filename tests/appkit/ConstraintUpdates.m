#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

static void report(const char *stage, NSView *parent, NSView *child) {
    printf("stage=%s parentDirty=%d childDirty=%d width=%.9g\n", stage,
            parent.needsLayout, child.needsLayout, child.frame.size.width);
    fflush(stdout);
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 640, 240)
                styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
        window.releasedWhenClosed = NO;
        NSView *parent = window.contentView;
        NSView *child = [[NSView alloc] initWithFrame:NSZeroRect];
        child.translatesAutoresizingMaskIntoConstraints = NO;
        [parent addSubview:child];
        NSLayoutConstraint *first = [child.widthAnchor constraintEqualToConstant:100];
        first.priority = 251;
        NSLayoutConstraint *second = [child.widthAnchor constraintEqualToConstant:200];
        second.priority = 250;
        [NSLayoutConstraint activateConstraints:@[
                [child.leadingAnchor constraintEqualToAnchor:parent.leadingAnchor],
                [child.topAnchor constraintEqualToAnchor:parent.topAnchor],
                [child.heightAnchor constraintEqualToConstant:20], first, second]];
        [window layoutIfNeeded];
        [parent layoutSubtreeIfNeeded];
        report("initial", parent, child);
        assert(child.frame.size.width == 100);

        first.constant = 125;
        report("constant-changed-before-layout", parent, child);
        [parent layoutSubtreeIfNeeded];
        report("constant-changed", parent, child);
        assert(child.frame.size.width == 125);

        second.priority = 252;
        report("priority-changed-before-layout", parent, child);
        [parent layoutSubtreeIfNeeded];
        report("priority-changed", parent, child);
        assert(child.frame.size.width == 200);

        first.constant = first.constant;
        report("constant-unchanged", parent, child);
        assert(!parent.needsLayout && !child.needsLayout);
        second.priority = second.priority;
        report("priority-unchanged", parent, child);
        assert(!parent.needsLayout && !child.needsLayout);

        NSLayoutConstraint *inactive = [child.widthAnchor constraintEqualToConstant:300];
        inactive.constant = 350;
        inactive.priority = 260;
        report("inactive-edited", parent, child);
        assert(!parent.needsLayout && !child.needsLayout);
        [parent layoutSubtreeIfNeeded];
        assert(child.frame.size.width == 200);
        assert(!window.isVisible);
        puts("ConstraintUpdates PASS");
        [window close];
        [child release];
        [window release];
    }
    return 0;
}
