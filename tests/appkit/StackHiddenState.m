#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

static void clearPending(NSStackView *stack) {
    [stack updateConstraintsForSubtreeIfNeeded];
    [stack layoutSubtreeIfNeeded];
    assert(!stack.needsUpdateConstraints);
    assert(!stack.needsLayout);
}

static void verifyPending(NSStackView *stack, BOOL expectedConstraints) {
    assert(stack.needsUpdateConstraints == expectedConstraints);
    assert(!stack.needsLayout);
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSView *a = [[[NSView alloc] initWithFrame:NSZeroRect] autorelease];
        NSView *b = [[[NSView alloc] initWithFrame:NSZeroRect] autorelease];
        NSView *plain = [[[NSView alloc] initWithFrame:NSZeroRect] autorelease];
        NSStackView *stack = [NSStackView stackViewWithViews:@[a, b]];
        [stack addSubview:plain];
        assert([stack respondsToSelector:@selector(detachedViews)]);
        assert(stack.detachedViews.count == 0);

        clearPending(stack);
        a.hidden = YES;
        verifyPending(stack, YES);
        assert(([stack.detachedViews isEqualToArray:@[a]]));
        NSArray *snapshot = stack.detachedViews;
        assert(([stack.arrangedSubviews isEqualToArray:@[a, b]]));
        assert(stack.subviews.count == 3 && a.superview == stack);
        clearPending(stack);
        a.hidden = YES;
        verifyPending(stack, NO);
        clearPending(stack);
        plain.hidden = YES;
        verifyPending(stack, NO);

        clearPending(stack);
        a.hidden = NO;
        verifyPending(stack, YES);
        assert(stack.detachedViews.count == 0);
        assert(([snapshot isEqualToArray:@[a]]));
        NSStackView *nonDetaching = [[[NSStackView alloc] initWithFrame:NSZeroRect] autorelease];
        nonDetaching.detachesHiddenViews = NO;
        NSView *other = [[[NSView alloc] initWithFrame:NSZeroRect] autorelease];
        [nonDetaching addArrangedSubview:other];
        (void)nonDetaching.fittingSize;
        clearPending(nonDetaching);
        other.hidden = YES;
        verifyPending(nonDetaching, NO);
        assert(nonDetaching.detachedViews.count == 0);
        assert(other.superview == nonDetaching);
        clearPending(nonDetaching);
        other.hidden = NO;
        verifyPending(nonDetaching, NO);

        stack.detachesHiddenViews = YES;
        clearPending(stack);
        a.hidden = YES;
        verifyPending(stack, YES);
        assert(([stack.detachedViews isEqualToArray:@[a]]));
        [a removeFromSuperview];
        assert(stack.detachedViews.count == 0);
        assert(([stack.arrangedSubviews isEqualToArray:@[b]]));
        puts("STACK HIDDEN STATE PASS member changes, unchanged flag, ordinary child, detachesNO, snapshots");
    }
    return 0;
}
