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
    unsigned _replayCount;
}
- (unsigned)replayCount;
- (id)coverage;
@end

@implementation ClipReplayProbe
- (void)clipToState:(O2ClipState *)state {
    _replayCount++;
    [super clipToState:state];
}

- (unsigned)replayCount {
    return _replayCount;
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

static void unchanged(CGColorSpaceRef rgb, CGImageRef mask, int useMask) {
    unsigned char reference[PIXEL_BYTES], restored[PIXEL_BYTES];
    CGContextRef first = makeContext(reference, rgb);
    CGContextRef second = makeContext(restored, rgb);
    if (useMask) {
        maskClip(first, mask);
        maskClip(second, mask);
    } else {
        pathClip(first);
        pathClip(second);
    }

#ifdef POMLET_OWNED_CLIP
    ClipReplayProbe *probe = (id)second;
    unsigned before = [probe replayCount];
    id coverage = [[probe coverage] retain];
    assert(coverage != nil);
#endif
    for (unsigned index = 0; index < 8; index++) {
        CGContextSaveGState(second);
        CGContextTranslateCTM(second, 20, 10);
        CGContextSetRGBFillColor(second, 0, 0, 0, 1);
        CGContextRestoreGState(second);
    }
#ifdef POMLET_OWNED_CLIP
    fprintf(stderr, "unchanged mask=%d replays=%u\n", useMask, [probe replayCount] - before);
    assert([probe replayCount] == before);
    assert([probe coverage] == coverage);
    [coverage release];
#endif
    fill(first);
    fill(second);
    meaningfulPixels(reference);
    meaningfulPixels(restored);
    assert(memcmp(reference, restored, PIXEL_BYTES) == 0);
    CGContextRelease(first);
    CGContextRelease(second);
}

static void nestedClip(CGColorSpaceRef rgb, CGImageRef mask) {
    unsigned char reference[PIXEL_BYTES], restored[PIXEL_BYTES];
    CGContextRef first = makeContext(reference, rgb);
    CGContextRef second = makeContext(restored, rgb);
    maskClip(first, mask);
    maskClip(second, mask);
    pathClip(first);
    pathClip(second);

#ifdef POMLET_OWNED_CLIP
    unsigned before = [(ClipReplayProbe *)second replayCount];
#endif
    CGContextSaveGState(second);
    CGContextClipToRect(second, CGRectMake(16, 12, 18, 14));
    CGContextSaveGState(second);
    CGContextClipToMask(second, CGRectMake(0, 0, WIDTH, HEIGHT), mask);
    CGContextRestoreGState(second);
    CGContextRestoreGState(second);
#ifdef POMLET_OWNED_CLIP
    assert([(ClipReplayProbe *)second replayCount] == before + 4);
#endif
    fill(first);
    fill(second);
    meaningfulPixels(reference);
    meaningfulPixels(restored);
    assert(memcmp(reference, restored, PIXEL_BYTES) == 0);
    CGContextRelease(first);
    CGContextRelease(second);
}

static void nestedAntialias(CGColorSpaceRef rgb) {
    unsigned char reference[PIXEL_BYTES], restored[PIXEL_BYTES];
    CGContextRef first = makeContext(reference, rgb);
    CGContextRef second = makeContext(restored, rgb);
    pathClip(first);
    pathClip(second);
    CGContextSaveGState(second);
    CGContextSetShouldAntialias(second, false);
    CGContextSaveGState(second);
    CGContextClipToRect(second, CGRectMake(10, 8, 30, 25));
    CGContextRestoreGState(second);
    CGContextSetShouldAntialias(second, true);
#ifdef POMLET_OWNED_CLIP
    unsigned before = [(ClipReplayProbe *)second replayCount];
#endif
    CGContextRestoreGState(second);
#ifdef POMLET_OWNED_CLIP
    assert([(ClipReplayProbe *)second replayCount] == before + 1);
#endif
    fill(first);
    fill(second);
    meaningfulPixels(reference);
    meaningfulPixels(restored);
    assert(memcmp(reference, restored, PIXEL_BYTES) == 0);
    CGContextRelease(first);
    CGContextRelease(second);
}

#ifdef POMLET_OWNED_CLIP
static void resizeInvalidates(CGColorSpaceRef rgb) {
    unsigned char pixels[PIXEL_BYTES];
    CGContextRef context = makeContext(pixels, rgb);
    ClipReplayProbe *probe = (id)context;
    CGContextClipToRect(context, CGRectMake(8, 7, 12, 15));
    unsigned before = [probe replayCount];
    CGContextSaveGState(context);
    [probe setWidth:WIDTH height:HEIGHT reallocateOnlyIfRequired:YES];
    CGContextRestoreGState(context);
    assert([probe replayCount] == before + 1);
    fill(context);
    CGPoint inside = CGContextConvertPointToDeviceSpace(context, CGPointMake(10, 8));
    CGPoint outside = CGContextConvertPointToDeviceSpace(context, CGPointMake(40, 8));
    unsigned insideIndex = (unsigned)inside.y * WIDTH + (unsigned)inside.x;
    unsigned outsideIndex = (unsigned)outside.y * WIDTH + (unsigned)outside.x;
    assert(insideIndex < WIDTH * HEIGHT && outsideIndex < WIDTH * HEIGHT);
    assert(pixels[insideIndex * 4 + 3] != 0);
    assert(pixels[outsideIndex * 4 + 3] == 0);
    CGContextRelease(context);
}
#endif

int main(void) {
#ifdef POMLET_OWNED_CLIP
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
#endif
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CGImageRef mask = makeMask(rgb);
    unchanged(rgb, mask, 0);
    unchanged(rgb, mask, 1);
    nestedClip(rgb, mask);
    nestedAntialias(rgb);
#ifdef POMLET_OWNED_CLIP
    resizeInvalidates(rgb);
#endif
    CGImageRelease(mask);
    CGColorSpaceRelease(rgb);
#ifdef POMLET_OWNED_CLIP
    [pool drain];
#endif
    puts("ClipRestorePixels PASS");
    return 0;
}
