#import <AppKit/AppKit.h>
#if __has_include(<Foundation/NSLayoutConstraint.h>)
#import <Foundation/NSLayoutConstraint.h>
#endif
#import "NSViewFittingSize.h"
#include <math.h>
#include <stdio.h>

static unsigned failures;

@interface QueryView : NSView {
@public
    NSSize metric;
    unsigned setters, layouts, updates, publicUpdates;
}
@end

@implementation QueryView
- (id)initWithFrame:(NSRect)frame {
    self = [super initWithFrame:frame];
    metric = NSMakeSize(NSViewNoIntrinsicMetric, NSViewNoIntrinsicMetric);
    return self;
}
- (NSSize)intrinsicContentSize { return metric; }
- (void)setFrame:(NSRect)frame { ++setters; [super setFrame:frame]; }
- (void)setFrameSize:(NSSize)size { ++setters; [super setFrameSize:size]; }
- (void)setFrameOrigin:(NSPoint)origin { ++setters; [super setFrameOrigin:origin]; }
- (void)layout { ++layouts; [super layout]; }
- (void)updateConstraints { ++updates; [super updateConstraints]; }
- (void)updateConstraintsForSubtreeIfNeeded {
    ++publicUpdates;
    [super updateConstraintsForSubtreeIfNeeded];
}
@end

@interface StandardInsetQueryView : QueryView
@end
@implementation StandardInsetQueryView
- (NSEdgeInsets)alignmentRectInsets { return NSEdgeInsetsMake(3, 5, 7, 11); }
@end

@interface InsetQueryView : QueryView
@end
@implementation InsetQueryView
- (NSRect)alignmentRectForFrame:(NSRect)frame { return NSInsetRect(frame, 2, 0); }
@end

@interface ThrowingQueryView : QueryView
@end
@implementation ThrowingQueryView
- (NSSize)intrinsicContentSize {
    @throw [NSException exceptionWithName:NSInternalInconsistencyException
        reason:@"synthetic intrinsic failure" userInfo:nil];
}
@end

static void verify(BOOL condition, const char *message) {
    printf("%s %s\n", condition ? "PASS" : "FAIL", message);
    if (!condition) ++failures;
}

static NSLayoutConstraint *makeConstraint(id first, NSInteger attribute, id second,
        NSInteger secondAttribute, CGFloat constant, float priority) {
    NSLayoutConstraint *result = [NSLayoutConstraint constraintWithItem:first attribute:attribute
        relatedBy:NSLayoutRelationEqual toItem:second attribute:secondAttribute multiplier:1 constant:constant];
    [result setPriority:priority];
    return result;
}

static void expectSize(QueryView *view, CGFloat width, CGFloat height, const char *message) {
    NSRect before = [view frame];
    view->setters = view->layouts = view->updates = view->publicUpdates = 0;
    [view setNeedsUpdateConstraints:YES];
    NSSize size = NSMakeSize(-99, -99);
    NSError *error = nil;
    BOOL success = NSViewCalculateFittingSize(view, &size, &error);
    printf("QUERY %s success=%d size=%g,%g updates=%u error=%s\n", message,
        success, (double)size.width, (double)size.height, view->updates,
        error ? [[error description] UTF8String] : "none");
    verify(success && fabs(size.width - width) < 1e-7 && fabs(size.height - height) < 1e-7,
        message);
    verify(NSEqualRects(before, [view frame]) && !view->setters && !view->layouts,
        "query preserves frames without layout or setters");
    verify(view->updates == 1 && view->publicUpdates == 1,
        "pending root constraints update once through public root entry");

    success = NSViewCalculateFittingSize(view, &size, &error);
    verify(success && fabs(size.width - width) < 1e-7 && fabs(size.height - height) < 1e-7 &&
        view->updates == 1 && view->publicUpdates == 2 && !view->setters && !view->layouts &&
        NSEqualRects(before, [view frame]),
        "repeat query invokes public update entry without new updates or geometry changes");

    [view setNeedsUpdateConstraints:YES];
    for (NSView *child in [view subviews])
        [child setNeedsUpdateConstraints:YES];
    NSSize publicSize = [view fittingSize];
    verify(fabs(publicSize.width - width) < 1e-7 && fabs(publicSize.height - height) < 1e-7,
        "public getter returns the solved fitting size");
    verify(view->updates == 2 && view->publicUpdates == 3 && !view->setters && !view->layouts &&
        NSEqualRects(before, [view frame]),
        "public getter updates pending constraints without layout or frame setters");
}

static void expectPublicFailure(QueryView *view, NSString *diagnostic) {
    NSRect before = [view frame];
    unsigned setters = view->setters, layouts = view->layouts;
    BOOL caught = NO;
    @try {
        (void)[view fittingSize];
    } @catch (NSException *exception) {
        NSString *reason = [exception reason];
        caught = [[exception name] isEqualToString:NSInternalInconsistencyException] &&
            [reason rangeOfString:NSStringFromClass([view class])].location != NSNotFound &&
            [reason rangeOfString:@"PomletPrivateConstraintLayout"].location != NSNotFound &&
            [reason rangeOfString:diagnostic].location != NSNotFound;
    }
    verify(caught, "public failure raises class and NSError diagnostic");
    verify(NSEqualRects(before, [view frame]) && view->setters == setters && view->layouts == layouts,
        "public failure does not apply frames or invoke layout");
}

int main(void) {
    @autoreleasepool {
        QueryView *root = [[QueryView alloc] initWithFrame:NSMakeRect(17, 23, 100, 70)];
        expectSize(root, 0, 0, "plain root ignores assigned frame");
        [root addConstraint:makeConstraint(root, NSLayoutAttributeWidth, nil, NSLayoutAttributeNotAnAttribute, 80, 50)];
        expectSize(root, 80, 0, "authored priority50 wins observed zero-size tie");
        [root release];

        QueryView *parent = [[QueryView alloc] initWithFrame:NSMakeRect(0, 0, 300, 150)];
        root = [[QueryView alloc] initWithFrame:NSMakeRect(17, 23, 100, 70)];
        root->metric = NSMakeSize(50, 20);
        [parent addSubview:root];
        [parent addConstraint:makeConstraint(root, NSLayoutAttributeWidth, nil, NSLayoutAttributeNotAnAttribute, 80, 1000)];
        expectSize(root, 50, 20, "query excludes ancestor-owned constraints");
        [root release];
        [parent release];

        root = [[QueryView alloc] initWithFrame:NSMakeRect(17, 23, 100, 70)];
        QueryView *child = [[QueryView alloc] initWithFrame:NSMakeRect(3, 4, 5, 6)];
        child->metric = NSMakeSize(50, 20);
        [child setTranslatesAutoresizingMaskIntoConstraints:NO];
        [root addSubview:child];
        [root addConstraint:makeConstraint(root, NSLayoutAttributeWidth, child, NSLayoutAttributeWidth, 20, 1000)];
        [root addConstraint:makeConstraint(root, NSLayoutAttributeHeight, child, NSLayoutAttributeHeight, 0, 1000)];
        child->setters = child->layouts = child->updates = child->publicUpdates = 0;
        [child setNeedsUpdateConstraints:YES];
        expectSize(root, 70, 20, "descendant intrinsic and required dimensions propagate");
        verify(!child->setters && !child->layouts && child->updates == 2 && !child->publicUpdates &&
            NSEqualRects([child frame], NSMakeRect(3, 4, 5, 6)),
            "participating child updates once per pending pass without applying frames");
        [child release];
        [root release];

        root = [[QueryView alloc] initWithFrame:NSMakeRect(0, 0, 100, 70)];
        [root addConstraint:makeConstraint(root, NSLayoutAttributeWidth, nil, NSLayoutAttributeNotAnAttribute, 10, 1000)];
        [root addConstraint:makeConstraint(root, NSLayoutAttributeWidth, nil, NSLayoutAttributeNotAnAttribute, 20, 1000)];
        NSSize size = NSMakeSize(123, 456);
        NSError *error = nil;
        verify(!NSViewCalculateFittingSize(root, &size, &error) && error &&
            NSEqualSizes(size, NSMakeSize(123, 456)),
            "required conflict returns an error without publishing a size");
        expectPublicFailure(root, @"Required layout relations are inconsistent");
        [root release];

        root = [[QueryView alloc] initWithFrame:NSMakeRect(0, 0, 100, 70)];
        child = [[QueryView alloc] initWithFrame:NSMakeRect(0, 0, 1000000000, 20)];
        [child setTranslatesAutoresizingMaskIntoConstraints:NO];
        [root addSubview:child];
        [root addConstraint:makeConstraint(child, NSLayoutAttributeWidth, nil, NSLayoutAttributeNotAnAttribute, 1000000000, 1000)];
        NSLayoutConstraint *tiny = [NSLayoutConstraint constraintWithItem:root attribute:NSLayoutAttributeWidth
            relatedBy:NSLayoutRelationEqual toItem:child attribute:NSLayoutAttributeWidth multiplier:1e-9 constant:0];
        [root addConstraint:tiny];
        error = nil;
        size = NSMakeSize(123, 456);
        verify(!NSViewCalculateFittingSize(root, &size, &error) && error &&
            NSEqualSizes(size, NSMakeSize(123, 456)),
            "dropped tiny coefficient cannot publish a violated required solution");
        expectPublicFailure(root, @"required constraint residual exceeds numerical tolerance");
        [child release];
        [root release];

        root = [[StandardInsetQueryView alloc] initWithFrame:NSMakeRect(0, 0, 100, 70)];
        root->metric = NSMakeSize(50, 20);
        expectSize(root, 66, 30, "declared alignment insets convert intrinsic alignment size to frame size");
        [root addConstraint:makeConstraint(root, NSLayoutAttributeWidth, nil, NSLayoutAttributeNotAnAttribute, 80, 1000)];
        expectSize(root, 96, 30, "required width constrains alignment width, returning frame width");
        [root release];

        root = [[StandardInsetQueryView alloc] initWithFrame:NSMakeRect(0, 0, 100, 70)];
        NSLayoutGuide *guide = [root safeAreaLayoutGuide];
        [root addConstraint:makeConstraint(root, NSLayoutAttributeWidth, guide, NSLayoutAttributeWidth, 0, 1000)];
        error = nil;
        verify(!NSViewCalculateFittingSize(root, &size, &error) && [error code] == 2,
            "full-bounds guide cannot alias its nonidentity aligned owner");
        expectPublicFailure(root, @"full-bounds guide on an aligned owner needs independent anchors");
        [root release];

        root = [[InsetQueryView alloc] initWithFrame:NSMakeRect(0, 0, 100, 70)];
        error = nil;
        verify(!NSViewCalculateFittingSize(root, &size, &error) && [error code] == 2,
            "custom alignment conversion remains an explicit unsupported gate");
        expectPublicFailure(root, @"custom or unavailable alignment conversions");
        [root release];

        root = [[ThrowingQueryView alloc] initWithFrame:NSZeroRect];
        size = NSMakeSize(123, 456);
        error = nil;
        verify(!NSViewCalculateFittingSize(root, &size, &error) &&
            [error code] == 6 &&
            [[error localizedDescription] isEqualToString:@"synthetic intrinsic failure"] &&
            NSEqualSizes(size, NSMakeSize(123, 456)),
            "Objective-C exception reason survives the C++ boundary without publishing a size");
        expectPublicFailure(root, @"synthetic intrinsic failure");
        [root release];
    }
    return failures ? 21 : 0;
}
