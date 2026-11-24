#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

static void verifyMembers(NSStackView *stack, NSArray *leading, NSArray *center, NSArray *trailing) {
    NSMutableArray *all = [NSMutableArray arrayWithArray:leading];
    [all addObjectsFromArray:center];
    [all addObjectsFromArray:trailing];
    assert([stack.arrangedSubviews isEqualToArray:all]);
    assert([stack.views isEqualToArray:all]);
    assert([[stack viewsInGravity:NSStackViewGravityLeading] isEqualToArray:leading]);
    assert([[stack viewsInGravity:NSStackViewGravityCenter] isEqualToArray:center]);
    assert([[stack viewsInGravity:NSStackViewGravityTrailing] isEqualToArray:trailing]);
    for (NSView *view in all) {
        assert(view.superview == stack);
        assert(!view.translatesAutoresizingMaskIntoConstraints);
    }
}

static void clearPending(NSStackView *stack) {
    stack.needsUpdateConstraints = NO;
    stack.needsLayout = NO;
}

static void verifyPending(NSStackView *stack) {
    assert(stack.needsUpdateConstraints && stack.needsLayout);
}

static void verifyDefaults(NSStackView *stack, BOOL translates) {
    assert(stack.spacing == 8);
    assert(stack.distribution == NSStackViewDistributionGravityAreas);
    assert(stack.orientation == NSUserInterfaceLayoutOrientationHorizontal);
    assert(stack.alignment == NSLayoutAttributeCenterY);
    assert(stack.detachesHiddenViews);
    assert(stack.translatesAutoresizingMaskIntoConstraints == translates);
}

static void verifySettings(NSStackView *stack) {
    clearPending(stack); stack.spacing = 8; verifyPending(stack);
    clearPending(stack); stack.spacing = 9; verifyPending(stack);
    clearPending(stack); stack.distribution = NSStackViewDistributionGravityAreas; verifyPending(stack);
    clearPending(stack); stack.distribution = NSStackViewDistributionFill; verifyPending(stack);
    clearPending(stack); stack.detachesHiddenViews = YES; verifyPending(stack);
    clearPending(stack); stack.detachesHiddenViews = NO; verifyPending(stack);
    clearPending(stack); stack.alignment = NSLayoutAttributeCenterY; verifyPending(stack);
    clearPending(stack); stack.orientation = NSUserInterfaceLayoutOrientationHorizontal; verifyPending(stack);
    clearPending(stack); stack.orientation = NSUserInterfaceLayoutOrientationVertical; verifyPending(stack);
    assert(stack.alignment == NSLayoutAttributeCenterX);
    stack.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    assert(stack.alignment == NSLayoutAttributeCenterY);

    NSInteger horizontal[] = {NSLayoutAttributeTop, NSLayoutAttributeBottom, NSLayoutAttributeCenterY,
                              NSLayoutAttributeFirstBaseline, NSLayoutAttributeLastBaseline};
    NSInteger vertical[] = {NSLayoutAttributeLeading, NSLayoutAttributeTrailing, NSLayoutAttributeCenterX,
                            NSLayoutAttributeFirstBaseline, NSLayoutAttributeLastBaseline};
    for (unsigned index = 0; index < 5; index++) {
        stack.alignment = horizontal[index];
        stack.orientation = NSUserInterfaceLayoutOrientationVertical;
        assert(stack.alignment == vertical[index]);
        stack.orientation = NSUserInterfaceLayoutOrientationHorizontal;
        assert(stack.alignment == horizontal[index]);
    }
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSStackView *stack = [[[NSStackView alloc] initWithFrame:NSMakeRect(1, 2, 200, 40)] autorelease];
        NSStackView *other = [NSStackView stackViewWithViews:@[]];
        verifyDefaults(stack, YES);
        verifyDefaults(other, NO);
        verifySettings(stack);

        NSView *a = [[[NSView alloc] initWithFrame:NSZeroRect] autorelease];
        NSView *b = [[[NSView alloc] initWithFrame:NSZeroRect] autorelease];
        NSView *c = [[[NSView alloc] initWithFrame:NSZeroRect] autorelease];
        NSView *plain = [[[NSView alloc] initWithFrame:NSZeroRect] autorelease];
        [stack addArrangedSubview:a];
        [stack addArrangedSubview:b];
        verifyMembers(stack, @[a, b], @[], @[]);
        [stack addSubview:plain];
        verifyMembers(stack, @[a, b], @[], @[]);
        assert(stack.subviews.count == 3 && plain.translatesAutoresizingMaskIntoConstraints);
        [stack addView:c inGravity:NSStackViewGravityCenter];
        verifyMembers(stack, @[a, b], @[c], @[]);
        [stack insertView:b atIndex:0 inGravity:NSStackViewGravityCenter];
        verifyMembers(stack, @[a], @[b, c], @[]);
        [stack insertArrangedSubview:c atIndex:0];
        verifyMembers(stack, @[c, a], @[b], @[]);

        NSArray *snapshot = stack.arrangedSubviews;
        clearPending(stack);
        [stack removeArrangedSubview:c];
        verifyPending(stack);
        verifyMembers(stack, @[a], @[b], @[]);
        assert(c.superview == stack && [stack.subviews containsObject:c]);
        assert(([snapshot isEqualToArray:@[c, a, b]]));
        [stack addView:c inGravity:NSStackViewGravityTrailing];
        verifyMembers(stack, @[a], @[b], @[c]);

        NSView *e = [[[NSView alloc] initWithFrame:NSZeroRect] autorelease];
        [stack setViews:@[e] inGravity:NSStackViewGravityCenter];
        verifyMembers(stack, @[a], @[e], @[c]);
        assert(b.superview == nil);
        [stack addView:a inGravity:NSStackViewGravityTrailing];
        verifyMembers(stack, @[], @[e], @[c, a]);
        NSView *f = [[[NSView alloc] initWithFrame:NSZeroRect] autorelease];
        [stack insertArrangedSubview:f atIndex:2];
        verifyMembers(stack, @[], @[e], @[c, f, a]);
        NSView *g = [[[NSView alloc] initWithFrame:NSZeroRect] autorelease];
        [stack addArrangedSubview:g];
        verifyMembers(stack, @[], @[e], @[c, f, a, g]);

        clearPending(stack);
        [e removeFromSuperview];
        verifyPending(stack);
        verifyMembers(stack, @[], @[], @[c, f, a, g]);
        clearPending(stack);
        clearPending(other);
        [other addArrangedSubview:c];
        verifyPending(stack);
        verifyPending(other);
        verifyMembers(stack, @[], @[], @[f, a, g]);
        verifyMembers(other, @[c], @[], @[]);
        clearPending(stack);
        [stack removeView:f];
        verifyPending(stack);
        verifyMembers(stack, @[], @[], @[a, g]);
        assert(f.superview == nil);

        clearPending(stack);
        [stack setVisibilityPriority:123 forView:g];
        verifyPending(stack);
        assert([stack visibilityPriorityForView:g] == 123);
        [stack addView:g inGravity:NSStackViewGravityCenter];
        assert([stack visibilityPriorityForView:g] == 123);
        [stack removeArrangedSubview:g];
        [stack addArrangedSubview:g];
        assert([stack visibilityPriorityForView:g] == 1000);
        [stack setVisibilityPriority:456 forView:g];
        [g removeFromSuperview];
        [stack addArrangedSubview:g];
        assert([stack visibilityPriorityForView:g] == 1000);
        puts("STACK MEMBERSHIP PASS defaults, settings, gravity ordering, snapshots, removal, reparenting");
    }
    return 0;
}
