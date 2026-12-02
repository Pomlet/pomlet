#import <AppKit/AppKit.h>
#include <stdio.h>
#include <stdlib.h>

#ifdef POMLET_PRIVATE_QUERY
static BOOL lifetimeStackDeallocated;
@interface LifetimeVisibilityStack : NSStackView
@end
@implementation LifetimeVisibilityStack
- (void)dealloc { lifetimeStackDeallocated = YES; [super dealloc]; }
@end
#endif

@interface VisibilityMetricView : NSView
@property NSSize metric;
@property unsigned hiddenSets;
@property unsigned hides;
@property unsigned unhides;
#ifdef POMLET_PRIVATE_QUERY
@property(assign) NSStackView *callbackStack;
@property(assign) NSView *callbackView;
@property unsigned callbackAction;
@property BOOL receiverDiedInCallback;
#endif
@end
@implementation VisibilityMetricView
- (NSSize)intrinsicContentSize { return _metric; }
- (void)setHidden:(BOOL)value { ++_hiddenSets; [super setHidden:value]; }
- (void)viewDidHide {
    ++_hides;
    [super viewDidHide];
#ifdef POMLET_PRIVATE_QUERY
    unsigned action = _callbackAction;
    _callbackAction = 0;
    if (action == 1) [_callbackStack setNeedsLayout:YES];
    if (action == 2) [_callbackView setHidden:YES];
    if (action == 3) [_callbackStack setVisibilityPriority:0 forView:_callbackView];
    if (action == 5) [NSException raise:NSInternalInconsistencyException format:@"visibility callback failure"];
    if (action == 4) {
        [_callbackStack removeFromSuperview];
        _receiverDiedInCallback = lifetimeStackDeallocated;
    }
#endif
}
- (void)viewDidUnhide { ++_unhides; [super viewDidUnhide]; }
@end

static void require(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr,"FAIL stack visibility %s\n",message);
        exit(1);
    }
}

static NSStackView *makeStack(VisibilityMetricView **first, VisibilityMetricView **second) {
    NSStackView *stack = [[[NSStackView alloc] initWithFrame:NSMakeRect(0,0,300,40)] autorelease];
    VisibilityMetricView *a = [[[VisibilityMetricView alloc] initWithFrame:NSZeroRect] autorelease];
    VisibilityMetricView *b = [[[VisibilityMetricView alloc] initWithFrame:NSZeroRect] autorelease];
    a.metric = NSMakeSize(50,20);
    b.metric = NSMakeSize(30,10);
    [stack addArrangedSubview:a];
    [stack addArrangedSubview:b];
    *first = a;
    *second = b;
    return stack;
}

static void requireFit(NSStackView *stack, NSSize expected, NSUInteger rows) {
    NSArray *children = [[stack subviews] copy];
    NSMutableArray *frames = [NSMutableArray array];
    for (NSView *child in children) [frames addObject:[NSValue valueWithRect:child.frame]];
    NSRect before = stack.frame;
    NSSize fit = stack.fittingSize;
    if (!NSEqualSizes(fit,expected) || stack.constraints.count != rows)
        fprintf(stderr,"fit=%gx%g rows=%lu expected %gx%g rows=%lu\n",fit.width,fit.height,
                (unsigned long)stack.constraints.count,expected.width,expected.height,(unsigned long)rows);
    require(NSEqualSizes(fit,expected) && stack.constraints.count == rows,"fitting and generated row count");
    require(NSEqualRects(before,stack.frame),"root fitting purity");
    for (NSUInteger index = 0; index != children.count; ++index) {
        NSView *child = [children objectAtIndex:index];
        require(NSEqualRects(child.frame,[[frames objectAtIndex:index] rectValue]),"child fitting purity");
        require(child.constraints.count == 2,"intrinsic wrappers remain on physical children");
    }
    [children release];
}

#ifndef POMLET_PRIVATE_QUERY
static void sdkControls(void) {
    VisibilityMetricView *a, *b;
    NSStackView *stack = makeStack(&a,&b);
    (void)stack.fittingSize;
    [stack layoutSubtreeIfNeeded];
    require(!stack.needsUpdateConstraints && !stack.needsLayout,"initial clean stack");
    b.hiddenSets = b.hides = b.unhides = 0;
    [stack setVisibilityPriority:0 forView:b];
    require(b.hidden && b.superview == stack && stack.subviews.count == 2,
            "priority zero hides without physical removal");
    require(stack.arrangedSubviews.count == 2 && stack.views.count == 2 &&
            [[stack viewsInGravity:1] count] == 2 &&
            [[stack viewsInGravity:1] objectAtIndex:1] == b,
            "priority zero preserves logical membership");
    require(stack.detachedViews.count == 1 && [stack.detachedViews objectAtIndex:0] == b &&
            [stack visibilityPriorityForView:b] == 0,"effective zero and detached identity");
    require(b.hiddenSets == 1 && b.hides == 1 && !b.unhides,"visibility zero public hidden dispatch");
    require(stack.needsUpdateConstraints && !stack.needsLayout,
            "changed zero on settled stack schedules only constraint update");
    requireFit(stack,NSMakeSize(50,20),11);
    [stack layoutSubtreeIfNeeded];
    NSUInteger hiddenSets = b.hiddenSets;
    [stack setVisibilityPriority:0 forView:b];
    require(!stack.needsUpdateConstraints && !stack.needsLayout && b.hiddenSets == hiddenSets,
            "same zero preserves clean pending state");
    [stack setVisibilityPriority:890 forView:b];
    require(!b.hidden && [stack visibilityPriorityForView:b] == 890 && !stack.detachedViews.count &&
            b.hiddenSets == hiddenSets + 1 && b.unhides == 1,
            "optional restore dispatches public hidden and callback");
    require(stack.needsUpdateConstraints && !stack.needsLayout,
            "changed restore on settled stack schedules only constraint update");
    requireFit(stack,NSMakeSize(88,20),16);
    [stack layoutSubtreeIfNeeded];
    hiddenSets = b.hiddenSets;
    [stack setVisibilityPriority:890 forView:b];
    require(!stack.needsUpdateConstraints && !stack.needsLayout && b.hiddenSets == hiddenSets,
            "same optional preserves clean pending state");
    [b setHidden:YES];
    require([stack visibilityPriorityForView:b] == 0,"manual hidden effective getter");
    [b setHidden:NO];
    require([stack visibilityPriorityForView:b] == 890,"manual unhide restores stored optional");
    [stack setVisibilityPriority:0 forView:b];
    [b setHidden:NO];
    require([stack visibilityPriorityForView:b] == 1000,"explicit zero clears stored optional");
    requireFit(stack,NSMakeSize(88,20),16);

    for (unsigned detaches = 0; detaches != 2; ++detaches) {
        NSStackView *wide = makeStack(&a,&b);
        wide.detachesHiddenViews = detaches;
        [wide setVisibilityPriority:890 forView:b];
        require(!b.hidden && b.superview == wide && !wide.detachedViews.count &&
                [wide visibilityPriorityForView:b] == 890,"wide optional stays visible in both modes");
        requireFit(wide,NSMakeSize(88,20),16);
    }
    puts("PASS stack visibility public controls");
}
#else
static void ownedControls(void) {
    VisibilityMetricView *a, *b;
    NSStackView *stack = makeStack(&a,&b);
    stack.detachesHiddenViews = NO;
    (void)stack.fittingSize;
    [stack layoutSubtreeIfNeeded];
    NSArray *oldRows = [stack.constraints copy];
    NSArray *oldSubviews = [stack.subviews copy];
    BOOL threw = NO;
    @try { [stack setVisibilityPriority:0 forView:b]; }
    @catch (NSException *exception) { threw = YES; }
    require(threw && !b.hidden && b.superview == stack &&
            [stack visibilityPriorityForView:b] == 1000 && !stack.detachedViews.count &&
            [stack.constraints isEqualToArray:oldRows] && [stack.subviews isEqualToArray:oldSubviews] &&
            stack.arrangedSubviews.count == 2 && !stack.needsUpdateConstraints && !stack.needsLayout,
            "unsupported physical detachment fails before mutation");
    [oldRows release];
    [oldSubviews release];

    stack = makeStack(&a,&b);
    (void)stack.fittingSize;
    [stack layoutSubtreeIfNeeded];
    b.callbackStack = stack;
    b.callbackAction = 1;
    [stack setVisibilityPriority:0 forView:b];
    require(stack.needsLayout,"hide callback layout invalidation survives setter");

    stack = makeStack(&a,&b);
    (void)stack.fittingSize;
    [stack layoutSubtreeIfNeeded];
    b.callbackStack = stack;
    b.callbackView = a;
    b.callbackAction = 2;
    [stack setVisibilityPriority:0 forView:b];
    require(a.hidden && b.hidden && stack.needsUpdateConstraints && stack.detachedViews.count == 2,
            "other child hide callback update invalidation survives");

    stack = makeStack(&a,&b);
    [stack setVisibilityPriority:890 forView:a];
    [stack setVisibilityPriority:890 forView:b];
    (void)stack.fittingSize;
    [stack layoutSubtreeIfNeeded];
    b.callbackStack = stack;
    b.callbackView = a;
    b.callbackAction = 3;
    [stack setVisibilityPriority:0 forView:b];
    require(a.hidden && b.hidden && stack.detachedViews.count == 2 &&
            [stack visibilityPriorityForView:a] == 0 && [stack visibilityPriorityForView:b] == 0,
            "nested visibility setter preserves both target transitions");
    [a setHidden:NO];
    [b setHidden:NO];
    require([stack visibilityPriorityForView:a] == 1000 && [stack visibilityPriorityForView:b] == 1000,
            "nested target guards preserve explicit zero storage clearing");
    stack = makeStack(&a,&b);
    (void)stack.fittingSize;
    [stack layoutSubtreeIfNeeded];
    b.callbackStack = stack;
    b.callbackAction = 5;
    threw = NO;
    @try { [stack setVisibilityPriority:0 forView:b]; }
    @catch (NSException *exception) { threw = [[exception reason] isEqualToString:@"visibility callback failure"]; }
    require(threw && b.hidden && stack.needsUpdateConstraints,
            "throwing hide callback preserves pending update and exception");
    (void)stack.fittingSize;
    [stack layoutSubtreeIfNeeded];
    require(!stack.needsUpdateConstraints && !stack.needsLayout,
            "throwing hide callback settles before guard restoration check");
    [b setHidden:NO];
    require(stack.needsUpdateConstraints && !stack.needsLayout,
            "throwing hide callback restores measured automatic hidden guard");

    NSView *parent = [[NSView alloc] initWithFrame:NSMakeRect(0,0,300,40)];
    LifetimeVisibilityStack *lifetimeStack;
    VisibilityMetricView *target = [[VisibilityMetricView alloc] initWithFrame:NSZeroRect];
    target.metric = NSMakeSize(50,20);
    @autoreleasepool {
        lifetimeStack = [[LifetimeVisibilityStack alloc] initWithFrame:NSMakeRect(0,0,300,40)];
        [parent addSubview:lifetimeStack];
        [lifetimeStack addArrangedSubview:target];
        (void)lifetimeStack.fittingSize;
        [lifetimeStack layoutSubtreeIfNeeded];
        [lifetimeStack release];
    }
    // The parent is now the receiver's only owner: no fitting snapshot or
    // autoreleased array may accidentally keep it alive through the callback.
    lifetimeStackDeallocated = NO;
    target.callbackStack = lifetimeStack;
    target.callbackAction = 4;
    [lifetimeStack setVisibilityPriority:0 forView:target];
    require(!target.receiverDiedInCallback && lifetimeStackDeallocated && parent.subviews.count == 0,
            "visibility receiver survives callback removing its last external owner");
    target.callbackStack = nil;
    [target release];
    [parent release];
    puts("PASS owned stack visibility callback controls");
}
#endif

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
#ifdef POMLET_PRIVATE_QUERY
        ownedControls();
#else
        sdkControls();
#endif
    }
    return 0;
}
