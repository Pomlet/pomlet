#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

static void settle(NSView *view) {
    [view updateConstraintsForSubtreeIfNeeded];
    [view layoutSubtreeIfNeeded];
}

static void expect(NSView *view, BOOL update, BOOL layout) {
    assert(view.needsUpdateConstraints == update);
    assert(view.needsLayout == layout);
}

int main(void) {
    @autoreleasepool {
        NSView *root = [[NSView alloc] initWithFrame:NSZeroRect];
        NSView *child = [[NSView alloc] initWithFrame:NSZeroRect];
        NSView *grandchild = [[NSView alloc] initWithFrame:NSZeroRect];
        [root addSubview:child];
        [child addSubview:grandchild];
        settle(root);
        expect(root, NO, NO);
        expect(child, NO, NO);
        expect(grandchild, NO, NO);

        child.needsLayout = YES;
        child.needsLayout = NO;
        root.needsLayout = NO;
        expect(root, NO, NO);
        expect(child, NO, YES);
        [child layoutSubtreeIfNeeded];
        expect(child, NO, NO);

        child.needsUpdateConstraints = YES;
        child.needsUpdateConstraints = NO;
        root.needsUpdateConstraints = NO;
        expect(root, NO, NO);
        expect(child, YES, NO);
        [child updateConstraintsForSubtreeIfNeeded];
        expect(child, NO, NO);

        grandchild.needsUpdateConstraints = YES;
        grandchild.needsLayout = YES;
        grandchild.needsUpdateConstraints = NO;
        grandchild.needsLayout = NO;
        root.needsUpdateConstraints = NO;
        root.needsLayout = NO;
        child.needsUpdateConstraints = NO;
        child.needsLayout = NO;
        expect(root, NO, NO);
        expect(child, NO, NO);
        expect(grandchild, YES, YES);
        settle(root);

        root.needsUpdateConstraints = YES;
        root.needsLayout = YES;
        child.needsUpdateConstraints = NO;
        child.needsLayout = NO;
        expect(root, YES, YES);
        expect(child, NO, NO);
        settle(root);

        child.hidden = YES;
        settle(root);
        grandchild.needsUpdateConstraints = YES;
        grandchild.needsLayout = YES;
        expect(root, NO, NO);
        expect(child, NO, NO);
        expect(grandchild, YES, YES);
        child.hidden = NO;
        settle(root);

        grandchild.needsUpdateConstraints = YES;
        grandchild.needsLayout = YES;
        [grandchild removeFromSuperview];
        settle(root);
        expect(root, NO, NO);
        expect(child, NO, NO);
        expect(grandchild, YES, YES);

        [grandchild release];
        [child release];
        [root release];
        puts("PASS PendingFlags: local getters, NO setters preserve pending work, engine consumes work, hidden and detached descendants");
    }
    return 0;
}
