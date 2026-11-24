#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#include <assert.h>

@interface DrawLayer : CALayer
@end

@implementation DrawLayer
- (void)drawInContext:(CGContextRef)context {
    CGAffineTransform t = CGContextGetCTM(context);
    CGFloat scale = self.contentsScale;
    CGRect bounds = self.bounds;
    BOOL flipped = self.contentsAreFlipped;
    assert(t.a == scale && t.b == 0 && t.c == 0);
    assert(t.d == (flipped ? -scale : scale));
    assert(t.tx == -scale * bounds.origin.x);
    assert(t.ty == scale * (flipped ? bounds.size.height + bounds.origin.y : -bounds.origin.y));
    fprintf(stderr, "DRAW layer=%p local=%d contents=%d ctm=%g,%g,%g,%g,%g,%g\n",
            self, self.geometryFlipped, self.contentsAreFlipped,
            t.a, t.b, t.c, t.d, t.tx, t.ty);
    CGContextSetRGBFillColor(context, 1, 0, 0, 1);
    CGContextFillRect(context, CGRectMake(0, 0, 20, 3));
    CGContextSetRGBFillColor(context, 0, 0, 1, 1);
    CGContextFillRect(context, CGRectMake(0, 12, 20, 3));
}
@end

int main(void) {
    @autoreleasepool {
        for (unsigned geometry = 0; geometry < 2; ++geometry) {
            for (unsigned bits = 0; bits < 8; ++bits) {
                @autoreleasepool {
                    DrawLayer *layers[3];
                    for (unsigned i = 0; i < 3; ++i) {
                        layers[i] = [[DrawLayer alloc] init];
                        layers[i].bounds = geometry ? CGRectMake(2, -3, 20.25, 15.25)
                                                   : CGRectMake(0, 0, 20, 15);
                        layers[i].contentsScale = geometry ? 1.5 : 1;
                        layers[i].geometryFlipped = (bits >> i) & 1;
                        if (i)
                            [layers[i - 1] addSublayer:layers[i]];
                    }

                    unsigned parity = 0;
                    for (unsigned i = 0; i < 3; ++i) {
                        parity ^= (bits >> i) & 1;
                        assert(layers[i].geometryFlipped == ((bits >> i) & 1));
                        assert(layers[i].contentsAreFlipped == parity);
                    }

                    fprintf(stderr, "LAYER bits=%u", bits);
                    for (unsigned i = 0; i < 3; ++i)
                        fprintf(stderr, " l%u=%d/%d", i, layers[i].geometryFlipped,
                                layers[i].contentsAreFlipped);
                    fprintf(stderr, "\n");

                    for (unsigned i = 0; i < 3; ++i) {
                        [layers[i] setNeedsDisplay];
                        [layers[i] displayIfNeeded];
                    }

                    for (unsigned i = 0; i < 3; ++i) {
                        [layers[i] release];
                    }
                }
            }
        }
        CALayer *a = [CALayer layer];
        CALayer *b = [CALayer layer];
        CALayer *child = [CALayer layer];
        assert(!a.geometryFlipped && !a.contentsAreFlipped);
        a.geometryFlipped = YES;
        [a addSublayer:child];
        assert(child.contentsAreFlipped);
        [b addSublayer:child];
        assert(!child.contentsAreFlipped);
        [child removeFromSuperlayer];
        assert(!child.contentsAreFlipped);
        child.geometryFlipped = YES;
        assert(child.contentsAreFlipped);
        fprintf(stderr, "LAYER FLIP DRAW PASS\n");
    }
    return 0;
}
