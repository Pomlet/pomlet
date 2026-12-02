#import <AppKit/AppKit.h>
#if defined(POMLET_PRIVATE_QUERY)
#import "NSViewFittingSize.h"
#endif
#include <stdio.h>
#include <math.h>

@interface OriginView : NSView {
@public
    BOOL flipped, recording;
    unsigned setters;
}
@end
@implementation OriginView
- (BOOL)isFlipped { return flipped; }
- (void)setFrame:(NSRect)frame { if (recording) ++setters; [super setFrame:frame]; }
- (void)setFrameSize:(NSSize)size { if (recording) ++setters; [super setFrameSize:size]; }
- (void)setFrameOrigin:(NSPoint)point { if (recording) ++setters; [super setFrameOrigin:point]; }
@end

static NSSize fit(NSView *view) {
#if defined(POMLET_PRIVATE_QUERY)
    NSSize size;
    NSError *error = nil;
    if (!NSViewCalculateFittingSize(view, &size, &error)) {
        fprintf(stderr, "QUERY ERROR %s\n", [[error description] UTF8String]);
        return NSMakeSize(-99, -99);
    }
    return size;
#else
    return [view fittingSize];
#endif
}

static unsigned run(BOOL flipped, BOOL scrolled) {
    OriginView *root = [[OriginView alloc] initWithFrame:NSMakeRect(17, 23, 100, 70)];
    OriginView *parent = [[OriginView alloc] initWithFrame:NSMakeRect(10, 10, 100, 60)];
    OriginView *child = [[OriginView alloc] initWithFrame:NSMakeRect(2, 3, 50, 20)];
    root->flipped = flipped;
    parent->flipped = !flipped;
    [parent setTranslatesAutoresizingMaskIntoConstraints:NO];
    [child setTranslatesAutoresizingMaskIntoConstraints:NO];
    [root addSubview:parent];
    [parent addSubview:child];
    [NSLayoutConstraint activateConstraints:@[
        [parent.leftAnchor constraintEqualToAnchor:root.leftAnchor constant:10],
        [parent.topAnchor constraintEqualToAnchor:root.topAnchor constant:10],
        [parent.widthAnchor constraintEqualToConstant:100],
        [parent.heightAnchor constraintEqualToConstant:60],
        [child.leftAnchor constraintEqualToAnchor:root.leftAnchor constant:7],
        [child.topAnchor constraintEqualToAnchor:root.topAnchor constant:3],
        [child.widthAnchor constraintEqualToConstant:50],
        [child.heightAnchor constraintEqualToConstant:20],
        [root.rightAnchor constraintEqualToAnchor:child.rightAnchor constant:10],
        [root.heightAnchor constraintEqualToConstant:70]
    ]];
    if (scrolled) {
        [root setBoundsOrigin:NSMakePoint(20, 30)];
        [parent setBoundsOrigin:NSMakePoint(11, 13)];
        [child setBoundsOrigin:NSMakePoint(5, 7)];
    }
    NSRect rootFrame = root.frame, parentFrame = parent.frame, childFrame = child.frame;
    NSRect rootBounds = root.bounds, parentBounds = parent.bounds, childBounds = child.bounds;
    root->recording = parent->recording = child->recording = YES;
    NSSize first = fit(root), second = fit(root);
    BOOL stable = NSEqualRects(rootFrame, root.frame) && NSEqualRects(parentFrame, parent.frame) &&
        NSEqualRects(childFrame, child.frame) && NSEqualRects(rootBounds, root.bounds) &&
        NSEqualRects(parentBounds, parent.bounds) && NSEqualRects(childBounds, child.bounds);
    unsigned callbacks = root->setters + parent->setters + child->setters;
    BOOL pass = fabs(first.width - 67) < 1e-7 && fabs(first.height - 70) < 1e-7 &&
        NSEqualSizes(first, second) && stable && !callbacks;
    printf("%s fitting origin flipped=%d scrolled=%d fit=%g,%g repeat=%g,%g stable=%d setters=%u\n",
        pass ? "PASS" : "FAIL", flipped, scrolled, (double)first.width, (double)first.height,
        (double)second.width, (double)second.height, stable, callbacks);
    [child release];
    [parent release];
    [root release];
    return !pass;
}

int main(void) {
    @autoreleasepool {
        unsigned failures = 0;
        for (unsigned flipped = 0; flipped < 2; ++flipped)
            for (unsigned scrolled = 0; scrolled < 2; ++scrolled)
                failures += run(flipped, scrolled);
        return failures ? 21 : 0;
    }
}
