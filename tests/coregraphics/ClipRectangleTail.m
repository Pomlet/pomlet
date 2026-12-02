#import <CoreGraphics/CoreGraphics.h>
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#ifdef POMLET_OWNED_CLIP
#import <Foundation/Foundation.h>
#import <Onyx2D/O2Context_builtin.h>
#import <Onyx2D/O2GraphicsState.h>
#import <Onyx2D/O2ClipState.h>
#import <Onyx2D/O2Surface.h>

@interface ClipReplayProbe : O2Context_builtin {
    BOOL _forceReplay;
}
- (void)setForceReplay:(BOOL)value;
- (id)coverage;
@end

@implementation ClipReplayProbe
- (void)clipToState:(O2ClipState *)state {
    if (_forceReplay) {
        _realizedClipValid = NO;
    }

    [super clipToState:state];
}

- (void)setForceReplay:(BOOL)value {
    _forceReplay = value;
}

- (id)coverage {
    return _clipContext;
}
@end
#endif

#define WIDTH 64
#define HEIGHT 48
#define ROW_BYTES (WIDTH * 4)
#define PIXEL_BYTES (ROW_BYTES * HEIGHT)

static CGContextRef makeContext(unsigned char *pixels, CGColorSpaceRef rgb) {
    memset(pixels, 0, PIXEL_BYTES);
#ifdef POMLET_OWNED_CLIP
    O2Surface *surface = [[O2Surface alloc] initWithBytes:pixels width:WIDTH
            height:HEIGHT bitsPerComponent:8 bytesPerRow:ROW_BYTES
            colorSpace:(O2ColorSpaceRef)rgb bitmapInfo:kCGImageAlphaPremultipliedLast];
    ClipReplayProbe *result = [[ClipReplayProbe alloc] initWithSurface:surface flipped:NO];
    [surface release];
    return (CGContextRef)result;
#else
    return CGBitmapContextCreate(pixels, WIDTH, HEIGHT, 8, ROW_BYTES, rgb,
                                (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
#endif
}

static CGImageRef makeMask(CGColorSpaceRef rgb) {
    static unsigned char values[] = {
        255,255,255,0, 255,255,255,64, 255,255,255,128, 255,255,255,255,
        255,255,255,255, 255,255,255,128, 255,255,255,64, 255,255,255,0
    };
    CGDataProviderRef provider = CGDataProviderCreateWithData(NULL, values, sizeof(values), NULL);
    CGImageRef mask = CGImageCreate(4, 2, 8, 32, 16, rgb, (CGBitmapInfo)kCGImageAlphaLast,
                                   provider, NULL, false, kCGRenderingIntentDefault);
    CGDataProviderRelease(provider);
    assert(mask != NULL);
    return mask;
}

static void pathClip(CGContextRef context) {
    CGContextBeginPath(context);
    CGContextMoveToPoint(context, 7.2, 5.7);
    CGContextAddLineToPoint(context, 57.6, 10.4);
    CGContextAddLineToPoint(context, 35.3, 44.1);
    CGContextClosePath(context);
    CGContextClip(context);
}

static void maskClip(CGContextRef context, CGImageRef mask) {
    CGContextSetInterpolationQuality(context, kCGInterpolationNone);
    CGContextTranslateCTM(context, 5, 4);
    CGContextScaleCTM(context, 0.8, 0.75);
    CGContextClipToMask(context, CGRectMake(0, 0, 64, 48), mask);
    CGContextConcatCTM(context, CGAffineTransformInvert(CGContextGetCTM(context)));
}

static void fill(CGContextRef context) {
    CGContextSetRGBFillColor(context, 0.8, 0.2, 0.6, 1);
    CGContextFillRect(context, CGRectMake(0, 0, WIDTH, HEIGHT));
}

static void meaningfulPixels(const unsigned char *pixels) {
    unsigned filled = 0, empty = 0;
    for (unsigned index = 0; index < WIDTH * HEIGHT; index++) {
        if (pixels[index * 4 + 3]) {
            filled++;
        } else {
            empty++;
        }
    }
    assert(filled > 0 && empty > 0);
}


#ifdef POMLET_OWNED_CLIP
static unsigned coverageChanged(ClipReplayProbe *probe, id previous) {
    unsigned changed = [probe coverage] != previous;
    [previous release];
    return changed;
}
#endif

static void paintStage(CGContextRef context, unsigned stage) {
    CGContextSetRGBFillColor(context, stage == 0 ? 1 : 0,
            stage == 1 ? 1 : 0, stage == 2 ? 1 : 0, 0.35);
    CGContextFillRect(context, CGRectMake(0, 0, WIDTH, HEIGHT));
}

static void rectangleTail(CGColorSpaceRef rgb, CGImageRef mask) {
    unsigned char pixels[PIXEL_BYTES], referencePixels[PIXEL_BYTES];
    CGContextRef context = makeContext(pixels, rgb);
    CGContextRef reference = makeContext(referencePixels, rgb);
#ifdef POMLET_OWNED_CLIP
    [(ClipReplayProbe *)reference setForceReplay:YES];
#endif
    maskClip(context, mask);
    pathClip(context);
    maskClip(reference, mask);
    pathClip(reference);

#ifdef POMLET_OWNED_CLIP
    ClipReplayProbe *probe = (id)context;
    unsigned replacements = 0;
#endif
    for (unsigned index = 0; index < 8; index++) {
        CGContextSaveGState(context);
        CGContextSaveGState(reference);
#ifdef POMLET_OWNED_CLIP
        id previous = [[probe coverage] retain];
#endif
        CGContextClipToRect(context, CGRectMake(25, 18, 8, 8));
        CGContextClipToRect(reference, CGRectMake(25, 18, 8, 8));
#ifdef POMLET_OWNED_CLIP
        replacements += coverageChanged(probe, previous);
        previous = [[probe coverage] retain];
#endif
        paintStage(context, 0);
        paintStage(reference, 0);
        assert(memcmp(pixels, referencePixels, PIXEL_BYTES) == 0);

        CGContextSaveGState(context);
        CGContextSaveGState(reference);
        CGContextClipToRect(context, CGRectMake(27, 19, 4, 5));
        CGContextClipToRect(reference, CGRectMake(27, 19, 4, 5));
        paintStage(context, 1);
        paintStage(reference, 1);
        assert(memcmp(pixels, referencePixels, PIXEL_BYTES) == 0);

        CGContextRestoreGState(context);
        CGContextRestoreGState(reference);
        paintStage(context, 2);
        paintStage(reference, 2);
        assert(memcmp(pixels, referencePixels, PIXEL_BYTES) == 0);

        CGContextRestoreGState(context);
        CGContextRestoreGState(reference);
#ifdef POMLET_OWNED_CLIP
        replacements += coverageChanged(probe, previous);
#endif
        paintStage(context, 3);
        paintStage(reference, 3);
        assert(memcmp(pixels, referencePixels, PIXEL_BYTES) == 0);
    }

    meaningfulPixels(pixels);
    unsigned outsideChild = 0;
    uint64_t checksum = 1469598103934665603ULL;
    for (unsigned y = 0; y < HEIGHT; y++) {
        for (unsigned x = 0; x < WIDTH; x++) {
            if (x < 25 && pixels[(y * WIDTH + x) * 4 + 3]) {
                outsideChild++;
            }
        }
    }
    for (unsigned index = 0; index < PIXEL_BYTES; index++) {
        checksum = (checksum ^ pixels[index]) * 1099511628211ULL;
    }
    assert(outsideChild > 0);
#ifdef POMLET_OWNED_CLIP
    unsigned expected = getenv("POMLET_EXPECT_REPLAY") ? 16 : 0;
    fprintf(stderr, "rectangle-tail replacements=%u expected=%u\n", replacements, expected);
    assert(replacements == expected);
#endif
    fprintf(stderr, "rectangle-tail checksum=%llx wider=%u\n",
            (unsigned long long)checksum, outsideChild);
    CGContextRelease(reference);
    CGContextRelease(context);
}

#ifdef POMLET_OWNED_CLIP
static void requireCoverageReplaced(ClipReplayProbe *probe, id previous, const char *name) {
    assert(previous != nil && [probe coverage] != nil);
    assert([probe coverage] != previous);
    [previous release];
    fprintf(stderr, "fallback %s PASS\n", name);
}

static void fallbacks(CGColorSpaceRef rgb, CGImageRef mask) {
    unsigned char pixels[PIXEL_BYTES];
    CGContextRef context = makeContext(pixels, rgb);
    ClipReplayProbe *probe = (id)context;
    maskClip(context, mask);

    CGContextSaveGState(context);
    id previous = [[probe coverage] retain];
    pathClip(context);
    requireCoverageReplaced(probe, previous, "nonrectangle");
    CGContextRestoreGState(context);

    CGContextSaveGState(context);
    previous = [[probe coverage] retain];
    CGContextRotateCTM(context, 0.2);
    CGContextClipToRect(context, CGRectMake(10, 10, 24, 20));
    requireCoverageReplaced(probe, previous, "rotated rectangle");
    CGContextRestoreGState(context);

    CGContextSaveGState(context);
    previous = [[probe coverage] retain];
    CGContextClipToMask(context, CGRectMake(0, 0, WIDTH, HEIGHT), mask);
    requireCoverageReplaced(probe, previous, "new mask");
    CGContextRestoreGState(context);

    CGContextSaveGState(context);
    previous = [[probe coverage] retain];
    CGContextSetShouldAntialias(context, false);
    CGContextClipToRect(context, CGRectMake(10, 10, 24, 20));
    requireCoverageReplaced(probe, previous, "antialias");
    CGContextRestoreGState(context);

    CGContextSaveGState(context);
    previous = [[probe coverage] retain];
    [probe setAntialiasingQuality:3];
    CGContextClipToRect(context, CGRectMake(10, 10, 24, 20));
    requireCoverageReplaced(probe, previous, "antialias quality");
    CGContextRestoreGState(context);

    CGContextSaveGState(context);
    previous = [[probe coverage] retain];
    CGContextSetInterpolationQuality(context, kCGInterpolationHigh);
    CGContextClipToRect(context, CGRectMake(10, 10, 24, 20));
    requireCoverageReplaced(probe, previous, "interpolation");
    CGContextRestoreGState(context);

    previous = [[probe coverage] retain];
    CGContextSaveGState(context);
    [probe setWidth:WIDTH height:HEIGHT reallocateOnlyIfRequired:YES];
    CGContextRestoreGState(context);
    requireCoverageReplaced(probe, previous, "same-size viewport reset");

    previous = [[probe coverage] retain];
    O2ContextDeviceClipReset_builtin(probe);
    [probe clipToState:O2ContextCurrentGState(probe)->_clipState];
    requireCoverageReplaced(probe, previous, "device reset");
    fill(context);
    meaningfulPixels(pixels);
    CGContextRelease(context);
}

static void changedPrefix(CGColorSpaceRef rgb, CGImageRef mask) {
    unsigned char pixels[PIXEL_BYTES];
    CGContextRef context = makeContext(pixels, rgb);
    ClipReplayProbe *probe = (id)context;
    CGContextSaveGState(context);
    CGContextClipToRect(context, CGRectMake(10, 10, 35, 25));
    maskClip(context, mask);
    O2ClipState *oldState = [O2ContextCurrentGState(probe)->_clipState retain];
    CGContextRestoreGState(context);
    CGContextClipToRect(context, CGRectMake(2, 2, 55, 40));
    maskClip(context, mask);

    id previous = [[probe coverage] retain];
    [probe clipToState:oldState];
    requireCoverageReplaced(probe, previous, "rectangle before mask");
    [oldState release];
    CGContextRelease(context);
}
#endif

int main(void) {
#ifdef POMLET_OWNED_CLIP
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
#endif
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CGImageRef mask = makeMask(rgb);
    rectangleTail(rgb, mask);
#ifdef POMLET_OWNED_CLIP
    fallbacks(rgb, mask);
    changedPrefix(rgb, mask);
#endif
    CGImageRelease(mask);
    CGColorSpaceRelease(rgb);
#ifdef POMLET_OWNED_CLIP
    [pool drain];
#endif
    puts("ClipRectangleTail PASS");
    return 0;
}
