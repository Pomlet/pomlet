// A view laid out on its own with -layoutSubtreeIfNeeded gets the frame its constraints give it,
// also when its superview is laid out with constraints but has not been laid out yet: the
// layout follows the current constraints, not the superview's stale frame
// (https://developer.apple.com/documentation/appkit/nsview/layoutsubtreeifneeded()).
#import <AppKit/AppKit.h>
#include <stdio.h>

static unsigned checks;
static void check(BOOL value, const char *name) {
    if (!value) {
        fprintf(stderr, "FAIL %s\n", name);
        exit(1);
    }
    ++checks;
}

static void pin(NSView *view, NSView *to) {
    [NSLayoutConstraint activateConstraints: @[
        [[view leadingAnchor] constraintEqualToAnchor: [to leadingAnchor]],
        [[view trailingAnchor] constraintEqualToAnchor: [to trailingAnchor]],
        [[view topAnchor] constraintEqualToAnchor: [to topAnchor]],
        [[view bottomAnchor] constraintEqualToAnchor: [to bottomAnchor]]
    ]];
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect: NSMakeRect(0, 0, 400, 200)
                                                       styleMask: NSWindowStyleMaskBorderless
                                                         backing: NSBackingStoreBuffered
                                                           defer: YES];
        NSView *container = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 800, 400)] autorelease];
        NSView *child = [[[NSView alloc] initWithFrame: NSZeroRect] autorelease];
        [container setTranslatesAutoresizingMaskIntoConstraints: NO];
        [child setTranslatesAutoresizingMaskIntoConstraints: NO];
        [[window contentView] addSubview: container];
        [container addSubview: child];
        pin(container, [window contentView]);
        pin(child, container);

        [child layoutSubtreeIfNeeded];
        check(NSEqualSizes([child frame].size, NSMakeSize(400, 200)),
              "the child gets the size the constraints give its superview");

        [window layoutIfNeeded];
        check(NSEqualSizes([container frame].size, NSMakeSize(400, 200)) &&
              NSEqualSizes([child frame].size, NSMakeSize(400, 200)), "a window layout agrees");
    }
    printf("PASS LayoutSubtreeStaleAncestor (%u checks)\n", checks);
    return 0;
}
