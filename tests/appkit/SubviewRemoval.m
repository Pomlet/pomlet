#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>

static unsigned destroyedParents;
static unsigned destroyedChildren;

@interface RemovalChild : NSView
@end
@implementation RemovalChild
- (void)dealloc {
    ++destroyedChildren;
    [super dealloc];
}
@end

@interface RemovalParent : NSView {
@public
    unsigned callbacks;
    unsigned mode;
    BOOL nested;
    NSLayoutConstraint *observedConstraint;
    NSView *destination;
}
@end
@implementation RemovalParent
- (void)willRemoveSubview:(NSView *)view {
    ++callbacks;
    assert(view.superview == self);
    assert([self.subviews containsObject:view]);
    assert([self.constraints containsObject:observedConstraint]);
    assert(observedConstraint.active);
    [super willRemoveSubview:view];

    if (!nested && mode) {
        nested = YES;
        if (mode == 1)
            [view removeFromSuperview];
        else if (mode == 2)
            [destination addSubview:view];
        else if (mode == 3)
            [self release];
        nested = NO;
    }
}
- (void)dealloc {
    ++destroyedParents;
    [super dealloc];
}
@end

static void ordinaryRemoval(BOOL reentrant, BOOL reparent) {
    RemovalParent *parent = [[RemovalParent alloc] initWithFrame:NSZeroRect];
    RemovalChild *child = [[RemovalChild alloc] initWithFrame:NSZeroRect];
    NSView *destination = [[NSView alloc] initWithFrame:NSZeroRect];
    child.translatesAutoresizingMaskIntoConstraints = NO;
    [parent addSubview:child];
    NSLayoutConstraint *constraint = [NSLayoutConstraint constraintWithItem:child
        attribute:NSLayoutAttributeWidth relatedBy:NSLayoutRelationEqual
        toItem:nil attribute:NSLayoutAttributeNotAnAttribute multiplier:1 constant:20];
    [parent addConstraint:constraint];
    parent->observedConstraint = constraint;
    parent->destination = destination;
    parent->mode = reentrant ? 1 : 0;
    if (reparent)
        [destination addSubview:child];
    else
        [child removeFromSuperview];

    assert(parent->callbacks == (reentrant ? 2 : 1));
    assert(parent.subviews.count == 0 && parent.constraints.count == 0);
    assert(!constraint.active);
    assert(child.superview == (reparent ? destination : nil));
    if (reparent)
        assert([destination.subviews containsObject:child]);
    [child release];
    [parent release];
    [destination release];
}

static void safetyRemoval(void) {
    RemovalParent *parent = [[RemovalParent alloc] initWithFrame:NSZeroRect];
    RemovalChild *child = [[RemovalChild alloc] initWithFrame:NSZeroRect];
    NSView *destination = [[NSView alloc] initWithFrame:NSZeroRect];
    child.translatesAutoresizingMaskIntoConstraints = NO;
    [parent addSubview:child];
    NSLayoutConstraint *constraint = [NSLayoutConstraint constraintWithItem:child
        attribute:NSLayoutAttributeWidth relatedBy:NSLayoutRelationEqual
        toItem:nil attribute:NSLayoutAttributeNotAnAttribute multiplier:1 constant:20];
    [parent addConstraint:constraint];
    parent->observedConstraint = constraint;
    parent->mode = 2;
    parent->destination = destination;
    [child removeFromSuperview];
    assert(parent->callbacks == 2 && parent.subviews.count == 0);
    assert(child.superview == destination && [destination.subviews containsObject:child]);
    assert(!constraint.active);
    [child release];
    [parent release];
    [destination release];

    unsigned parentsBefore = destroyedParents, childrenBefore = destroyedChildren;
    NSAutoreleasePool *lifetimePool = [NSAutoreleasePool new];
    parent = [[RemovalParent alloc] initWithFrame:NSZeroRect];
    child = [[RemovalChild alloc] initWithFrame:NSZeroRect];
    child.translatesAutoresizingMaskIntoConstraints = NO;
    [parent addSubview:child];
    constraint = [NSLayoutConstraint constraintWithItem:child attribute:NSLayoutAttributeWidth
        relatedBy:NSLayoutRelationEqual toItem:nil attribute:NSLayoutAttributeNotAnAttribute
        multiplier:1 constant:20];
    [parent addConstraint:constraint];
    parent->observedConstraint = constraint;
    parent->mode = 3;
    [child release];
    [child removeFromSuperview];
    [lifetimePool drain];
    assert(destroyedParents == parentsBefore + 1 && destroyedChildren == childrenBefore + 1);
}

int main(int argc, char **argv) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        ordinaryRemoval(NO, NO);
        ordinaryRemoval(YES, NO);
        ordinaryRemoval(NO, YES);
        puts("SUBVIEW REMOVAL PASS ordinary callback order, nested removal, reparenting");
        if (argc == 2 && strcmp(argv[1], "--safety") == 0) {
            // Native reentrant reparenting leaves inconsistent hierarchy state.
            safetyRemoval();
            puts("SUBVIEW REMOVAL SAFETY PASS nested reparenting and callback lifetime");
        }
    }
    return 0;
}
