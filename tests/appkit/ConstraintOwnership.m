#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

static unsigned destroyed;

@interface OwnerView : NSView
@end

@implementation OwnerView
- (void)dealloc {
    destroyed++;
    [super dealloc];
}
@end

static BOOL owns(NSView *view, NSLayoutConstraint *constraint) {
    return [[view constraints] indexOfObjectIdenticalTo:constraint] != NSNotFound;
}

static void verifyState(const char *name, NSView *grand, NSView *parent,
        NSView *child, NSLayoutConstraint *constraint, NSView *expectedOwner) {
    printf("OWN name=%s active=%d grand=%d parent=%d child=%d\n", name,
            constraint.active, owns(grand, constraint), owns(parent, constraint),
            owns(child, constraint));
    fflush(stdout);

    assert(constraint.active == (expectedOwner != nil));
    assert(owns(grand, constraint) == (expectedOwner == grand));
    assert(owns(parent, constraint) == (expectedOwner == parent));
    assert(owns(child, constraint) == (expectedOwner == child));
}

static void clearLayout(NSView *grand, NSView *parent, NSView *child) {
    grand.needsLayout = NO;
    parent.needsLayout = NO;
    child.needsLayout = NO;
}

int main(void) {
    @autoreleasepool {
        NSView *grand = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 300, 200)];
        NSView *parent = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 200, 100)];
        NSView *child = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 100, 50)];
        [grand addSubview:parent];
        [parent addSubview:child];
        NSLayoutConstraint *constraint = [[child.widthAnchor constraintEqualToConstant:80] retain];

        [parent addConstraint:constraint];
        verifyState("explicit-parent", grand, parent, child, constraint, parent);

        clearLayout(grand, parent, child);
        constraint.constant = 81;
        assert(grand.needsLayout && parent.needsLayout);
        clearLayout(grand, parent, child);
        constraint.priority = 999;
        assert(grand.needsLayout && parent.needsLayout);

        [parent addConstraint:constraint];
        verifyState("duplicate-parent", grand, parent, child, constraint, parent);
        assert([[parent constraints] count] == 1);

        [grand addConstraint:constraint];
        verifyState("active-readd-grand", grand, parent, child, constraint, grand);
        [child removeConstraint:constraint];
        verifyState("remove-wrong-child", grand, parent, child, constraint, grand);
        constraint.active = NO;
        verifyState("deactivate", grand, parent, child, constraint, nil);
        constraint.active = YES;
        verifyState("infer-activate", grand, parent, child, constraint, child);
        [parent addConstraint:constraint];
        verifyState("active-readd-parent", grand, parent, child, constraint, parent);

        constraint.active = NO;
        [parent addConstraint:constraint];
        [parent removeConstraint:constraint];
        verifyState("remove-actual", grand, parent, child, constraint, nil);
        [parent addConstraint:constraint];
        [child removeFromSuperview];
        verifyState("detach-child", grand, parent, child, constraint, nil);
        [parent addSubview:child];
        constraint.active = YES;
        verifyState("reactivate-after-detach", grand, parent, child, constraint, child);
        constraint.active = NO;

        [constraint release];

        // The old owner's array is the only remaining retain after this pool.
        NSLayoutConstraint *borrowed;
        @autoreleasepool {
            borrowed = [child.heightAnchor constraintEqualToConstant:30];
            [parent addConstraint:borrowed];
        }
        [grand addConstraint:borrowed];
        verifyState("transfer-last-owner-retain", grand, parent, child, borrowed, grand);
        [grand removeConstraint:borrowed];

        [child release];
        [parent release];
        [grand release];

        NSView *retainedChild = [[NSView alloc] initWithFrame:NSZeroRect];
        NSLayoutConstraint *survivor;
        @autoreleasepool {
            OwnerView *owner = [[OwnerView alloc] initWithFrame:NSZeroRect];
            [owner addSubview:retainedChild];
            survivor = [[retainedChild.widthAnchor constraintEqualToConstant:10] retain];
            [owner addConstraint:survivor];
            [owner release];
        }

        assert(destroyed == 1);
        assert(!survivor.active);
        assert(!owns(retainedChild, survivor));
        assert(survivor.firstItem == retainedChild);
        survivor.constant = 11;
        survivor.priority = 999;
        survivor.active = YES;
        assert(survivor.active && owns(retainedChild, survivor));
        survivor.active = NO;
        [survivor release];
        [retainedChild release];
        puts("ConstraintOwnership PASS");
    }
    return 0;
}
