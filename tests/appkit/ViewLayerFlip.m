#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#include <assert.h>
#include <math.h>
#include <stdio.h>

@interface FlipView : NSView {
    BOOL _flip;
}
- (instancetype)initWithFrame:(NSRect)frame flipped:(BOOL)flipped;
@end

@implementation FlipView
- (instancetype)initWithFrame:(NSRect)frame flipped:(BOOL)flipped {
    self = [super initWithFrame:frame];
    _flip = flipped;
    return self;
}

- (BOOL)isFlipped {
    return _flip;
}
@end


static void settledHierarchy(void) {
    for (unsigned bits = 0; bits < 8; bits++) {
        @autoreleasepool {
            FlipView *views[3];
            for (unsigned index = 0; index < 3; index++) {
                views[index] = [[FlipView alloc] initWithFrame:NSMakeRect(index ? 4 : 0,
                        index ? 7 : 0, 80 - index * 10, 60 - index * 10)
                        flipped:(bits >> index) & 1];
                if (index) {
                    [views[index - 1] addSubview:views[index]];
                }
            }
            for (unsigned index = 0; index < 3; index++) {
                views[index].wantsLayer = YES;
            }
            [views[0] layoutSubtreeIfNeeded];

            for (unsigned index = 0; index < 3; index++) {
                CALayer *layer = views[index].layer;
                BOOL own = (bits >> index) & 1;
                BOOL parent = index ? (bits >> (index - 1)) & 1 : NO;
                assert(layer != nil);
                assert(layer.geometryFlipped == (own != parent));
                assert(layer.contentsAreFlipped == own);
                if (index) {
                    assert(layer.superlayer == views[index - 1].layer);
                    NSPoint viewPoint = [views[index] convertPoint:NSMakePoint(5, 3) toView:views[0]];
                    CGPoint layerPoint = [layer convertPoint:CGPointMake(5, 3) toLayer:views[0].layer];
                    fprintf(stderr, "bits=%u child=%u viewPoint=%g,%g layerPoint=%g,%g\n",
                            bits, index, viewPoint.x, viewPoint.y, layerPoint.x, layerPoint.y);
                    assert(fabs(viewPoint.x - layerPoint.x) < 0.00001);
                    assert(fabs(viewPoint.y - layerPoint.y) < 0.00001);
                }
            }
            for (unsigned remaining = 3; remaining > 0; remaining--) {
                [views[remaining - 1] release];
            }
        }
    }
}

static void transitions(void) {
    FlipView *first = [[FlipView alloc] initWithFrame:NSMakeRect(0, 0, 80, 60) flipped:NO];
    FlipView *second = [[FlipView alloc] initWithFrame:NSMakeRect(0, 0, 80, 60) flipped:YES];
    FlipView *child = [[FlipView alloc] initWithFrame:NSMakeRect(4, 7, 30, 25) flipped:YES];
    first.wantsLayer = YES;
    second.wantsLayer = YES;
    child.wantsLayer = YES;
    CALayer *identity = [child.layer retain];
    assert(identity.geometryFlipped && identity.contentsAreFlipped);

    [first addSubview:child];
    child.frame = NSMakeRect(4, 7, 31, 25);
    fprintf(stderr, "TRANSITION first parent=%d local=%d contents=%d\n",
            child.layer.superlayer == first.layer, child.layer.geometryFlipped, child.layer.contentsAreFlipped);
    assert(child.layer == identity);
    assert(child.layer.geometryFlipped);

    [second addSubview:child];
    child.frame = NSMakeRect(4, 7, 32, 25);
    fprintf(stderr, "TRANSITION second parent=%d local=%d contents=%d\n",
            child.layer.superlayer == second.layer, child.layer.geometryFlipped, child.layer.contentsAreFlipped);
    assert(child.layer == identity);
    assert(!child.layer.geometryFlipped);

    [child removeFromSuperview];
    child.frame = NSMakeRect(4, 7, 33, 25);
    fprintf(stderr, "TRANSITION detached parent=%d local=%d contents=%d\n",
            child.layer.superlayer != nil, child.layer.geometryFlipped, child.layer.contentsAreFlipped);
    assert(child.layer == identity);
    assert(child.layer.geometryFlipped);
    assert(child.layer.contentsAreFlipped);

    [first addSubview:child];
    CALayer *custom = [CALayer layer];
    custom.geometryFlipped = NO;
    CGColorRef color = CGColorCreateGenericRGB(0.2, 0.4, 0.6, 1);
    custom.backgroundColor = color;
    CGColorRelease(color);
    child.layer = custom;
    child.frame = NSMakeRect(4, 7, 34, 25);
    assert(child.layer == custom);
    assert(child.layer.geometryFlipped);
    assert(child.layer.backgroundColor == color);

    [identity release];
    [child release];
    [first release];
    [second release];
}

int main(void) {
    @autoreleasepool {
        settledHierarchy();
        transitions();
    }
    puts("ViewLayerFlip PASS");
    return 0;
}
