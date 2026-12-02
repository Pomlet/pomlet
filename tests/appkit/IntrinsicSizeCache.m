#import <AppKit/AppKit.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

@interface CacheView : NSView
@property NSSize metric;
@property unsigned reads;
@property unsigned invalidations;
@property unsigned setters;
@end
@implementation CacheView
- (NSSize)intrinsicContentSize { ++_reads; return _metric; }
- (void)invalidateIntrinsicContentSize { ++_invalidations; [super invalidateIntrinsicContentSize]; }
- (void)setFrame:(NSRect)value { ++_setters; [super setFrame:value]; }
- (void)setFrameSize:(NSSize)value { ++_setters; [super setFrameSize:value]; }
- (void)setFrameOrigin:(NSPoint)value { ++_setters; [super setFrameOrigin:value]; }
@end

@interface MissingSuperView : CacheView
@end
@implementation MissingSuperView
- (void)updateConstraints {}
@end

static void require(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "FAIL %s\n", message);
        exit(21);
    }
}

static CacheView *makeView(NSSize metric) {
    CacheView *view = [[CacheView alloc] initWithFrame:NSMakeRect(3, 4, 100, 30)];
    view.metric = metric;
    return view;
}

static void fit(CacheView *view, NSSize expected, unsigned reads, const char *phase) {
    NSRect frame = view.frame, bounds = view.bounds;
    unsigned setters = view.setters;
    NSSize actual = view.fittingSize;
    printf("CACHE %s actual=%g,%g reads=%u pending=%d\n", phase,
            actual.width, actual.height, view.reads, view.needsUpdateConstraints);
    fflush(stdout);
    require(fabs(actual.width - expected.width) < 1e-7 &&
            fabs(actual.height - expected.height) < 1e-7, "expected fitting size");
    require(view.reads == reads, "one intrinsic sample at the native lifecycle boundary");
    require(NSEqualRects(frame, view.frame) && NSEqualRects(bounds, view.bounds) &&
            setters == view.setters, "fitting preserves geometry without setters");
    require(!view.needsUpdateConstraints, "successful update clears pending flag");
}

static NSLayoutConstraint *wrapper(NSView *view, NSInteger attribute) {
    Class kind = NSClassFromString(@"NSContentSizeLayoutConstraint");
    require(kind != Nil, "intrinsic wrapper base class exists");
    for (NSLayoutConstraint *constraint in view.constraints)
        if ([constraint isKindOfClass:kind] && constraint.firstAttribute == attribute)
            return constraint;
    return nil;
}

static void checkWrapper(NSLayoutConstraint *constraint, NSView *view, CGFloat metric) {
    require(constraint != nil && constraint.firstItem == view && constraint.secondItem == nil,
            "wrapper has the view as its single item");
    require(constraint.active && constraint.priority == 1000 && constraint.constant == metric,
            "observable wrapper metadata");
}

static void cacheMatrix(void) {
    for (unsigned attached = 0; attached != 2; ++attached) {
        for (unsigned translates = 0; translates != 2; ++translates) {
            for (unsigned hasMetric = 0; hasMetric != 2; ++hasMetric) {
                NSView *parent = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 200, 40)];
                CacheView *view = makeView(hasMetric ? NSMakeSize(50, 20) : NSMakeSize(-1, -1));
                view.translatesAutoresizingMaskIntoConstraints = translates;
                if (attached)
                    [parent addSubview:view];
                require(view.needsUpdateConstraints, "new view begins with pending constraints");
                fit(view, hasMetric ? NSMakeSize(50, 20) : NSZeroSize, 1, "initial");
                require(view.constraints.count == (!translates && hasMetric ? 2 : 0),
                        "only nontranslated valid metrics install wrappers");
                view.metric = NSMakeSize(60, 25);
                fit(view, translates ? NSMakeSize(60, 25) :
                        hasMetric ? NSMakeSize(50, 20) : NSZeroSize,
                        translates ? 2 : 1, "changed-without-invalidation");
                [view invalidateIntrinsicContentSize];
                fit(view, NSMakeSize(60, 25), translates ? 3 : 2, "invalidated");
                if (!translates) {
                    checkWrapper(wrapper(view, NSLayoutAttributeWidth), view, 60);
                    checkWrapper(wrapper(view, NSLayoutAttributeHeight), view, 25);
                }
                [view release];
                [parent release];
            }
        }
    }
}

static void wrapperLifecycle(void) {
    CacheView *view = makeView(NSMakeSize(50, 20));
    view.translatesAutoresizingMaskIntoConstraints = NO;
    fit(view, NSMakeSize(50, 20), 1, "lifecycle-initial");
    NSLayoutConstraint *width = [wrapper(view, NSLayoutAttributeWidth) retain];
    NSLayoutConstraint *height = [wrapper(view, NSLayoutAttributeHeight) retain];
    view.invalidations = 0;
    [view setContentHuggingPriority:250 forOrientation:NSLayoutConstraintOrientationHorizontal];
    require(!view.invalidations && !view.needsUpdateConstraints, "same CHCR does not invalidate");
    [view setContentHuggingPriority:333 forOrientation:NSLayoutConstraintOrientationHorizontal];
    require(view.invalidations == 1 && view.needsUpdateConstraints && width.active && height.active,
            "changed CHCR invalidates once and defers metadata replacement");
    fit(view, NSMakeSize(50, 20), 2, "changed-hugging");
    require(wrapper(view, NSLayoutAttributeWidth) != width && !width.active &&
            wrapper(view, NSLayoutAttributeHeight) == height, "only changed CHCR axis is replaced");
    [width release];
    width = [wrapper(view, NSLayoutAttributeWidth) retain];

    [view removeConstraint:width];
    require(!view.needsUpdateConstraints, "manual removal does not invalidate intrinsic cache");
    fit(view, NSMakeSize(0, 20), 2, "removed-width");
    view.metric = NSMakeSize(60, 25);
    [view invalidateIntrinsicContentSize];
    fit(view, NSMakeSize(0, 25), 3, "removed-width-metric-changed");
    require(!width.active && width.constant == 60 && height.constant == 25 &&
            wrapper(view, NSLayoutAttributeHeight) == height,
            "metric change updates cached wrappers in place without restoring removal");
    [view setContentHuggingPriority:334 forOrientation:NSLayoutConstraintOrientationHorizontal];
    fit(view, NSMakeSize(60, 25), 4, "removed-width-chcr-changed");
    require(wrapper(view, NSLayoutAttributeWidth) != width && !width.active,
            "CHCR replacement restores a removed axis");
    [width release];
    width = [wrapper(view, NSLayoutAttributeWidth) retain];
    view.metric = NSMakeSize(-1, 25);
    [view invalidateIntrinsicContentSize];
    fit(view, NSMakeSize(0, 25), 5, "no-metric");
    require(!width.active && wrapper(view, NSLayoutAttributeWidth) == nil, "NoMetric removes old axis");
    view.metric = NSMakeSize(60, 25);
    [view invalidateIntrinsicContentSize];
    fit(view, NSMakeSize(60, 25), 6, "metric-restored");
    require(wrapper(view, NSLayoutAttributeWidth) != width, "restored metric creates a new axis");
    [width release];
    width = [wrapper(view, NSLayoutAttributeWidth) retain];

    unsigned invalidations = view.invalidations;
    view.translatesAutoresizingMaskIntoConstraints = YES;
    require(!width.active && !height.active && view.constraints.count == 0 &&
            view.needsUpdateConstraints && view.invalidations == invalidations,
            "translation removes wrappers immediately without public invalidation");
    view.metric = NSMakeSize(70, 30);
    fit(view, NSMakeSize(70, 30), 7, "translated-fresh");
    view.translatesAutoresizingMaskIntoConstraints = NO;
    require(view.constraints.count == 0 && view.needsUpdateConstraints &&
            view.invalidations == invalidations, "untranslation defers fresh wrapper creation");
    fit(view, NSMakeSize(70, 30), 8, "untranslated-new-pair");
    [width release];
    [height release];
    [view release];
}

static void prioritySemantics(void) {
    CacheView *view = makeView(NSMakeSize(50, 20));
    view.translatesAutoresizingMaskIntoConstraints = NO;
    NSLayoutConstraint *limit = [view.widthAnchor constraintLessThanOrEqualToConstant:30];
    limit.priority = 500;
    limit.active = YES;
    fit(view, NSMakeSize(50, 20), 1, "compression-wins-optional-limit");
    [view setContentCompressionResistancePriority:444 forOrientation:NSLayoutConstraintOrientationHorizontal];
    fit(view, NSMakeSize(30, 20), 2, "optional-limit-wins-compression");
    checkWrapper(wrapper(view, NSLayoutAttributeWidth), view, 50);
    [view release];
}

static void failureAndLifetime(void) {
    MissingSuperView *bad = [[MissingSuperView alloc] initWithFrame:NSZeroRect];
    bad.metric = NSMakeSize(50, 20);
    bad.translatesAutoresizingMaskIntoConstraints = NO;
    BOOL caught = NO;
    @try { (void)bad.fittingSize; }
    @catch (NSException *exception) {
        caught = [exception.name isEqualToString:NSInternalInconsistencyException];
    }
    require(caught, "missing super update raises instead of publishing a fabricated snapshot");
    [bad release];

    NSLayoutConstraint *escaped;
    @autoreleasepool {
        CacheView *view = makeView(NSMakeSize(50, 20));
        view.translatesAutoresizingMaskIntoConstraints = NO;
        (void)view.fittingSize;
        escaped = [wrapper(view, NSLayoutAttributeWidth) retain];
        [view release];
    }
#ifdef POMLET_PRIVATE_QUERY
    require(escaped.firstItem == nil && !escaped.active, "escaped wrapper does not retain or dangle its view");
#endif
    escaped.constant = 99;
    escaped.priority = 999;
    [escaped release];
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSView *plain = [[NSView alloc] initWithFrame:NSZeroRect];
        NSStackView *stack = [[NSStackView alloc] initWithFrame:NSZeroRect];
        require(plain.needsUpdateConstraints && stack.needsUpdateConstraints,
                "plain and stack views start pending");
        [plain release];
        [stack release];
        cacheMatrix();
        wrapperLifecycle();
        prioritySemantics();
        failureAndLifetime();
        puts("IntrinsicSizeCache PASS");
    }
    return 0;
}
