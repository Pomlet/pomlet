#import <CoreGraphics/CoreGraphics.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>

#ifdef POMLET_OWNED_CLIP
#import <Onyx2D/O2Image.h>
static O2ImageFunction_read_a8u originalReader;
static unsigned reads;

static uint8_t *countRead(O2Image *image, int x, int y, uint8_t *span, int length) {
    reads++;
    return originalReader(image, x, y, span, length);
}
#endif

enum { Width = 64, Height = 48, PixelBytes = Width * Height * 4 };

static void maskBytes(unsigned char *bytes, unsigned seed) {
    for (unsigned i = 0; i < 16; i++) {
        unsigned char alpha = (i * 37 + seed) % 256;
        bytes[i * 4] = bytes[i * 4 + 1] = bytes[i * 4 + 2] = alpha;
        bytes[i * 4 + 3] = alpha;
    }
}

static CGImageRef snapshot(CGColorSpaceRef rgb) {
    unsigned char pixels[64];
    maskBytes(pixels, 11);
    CGContextRef context = CGBitmapContextCreate(pixels, 4, 4, 8, 16, rgb,
                                                (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    assert(context);
    CGImageRef result = CGBitmapContextCreateImage(context);
    CGContextRelease(context);
    // A snapshot must own its pixels after the source storage changes.
    memset(pixels, 0, sizeof(pixels));
    assert(result);
    return result;
}

static void triangle(CGContextRef context) {
    CGContextBeginPath(context);
    CGContextMoveToPoint(context, 1.5, 2.5);
    CGContextAddLineToPoint(context, 61.5, 8.5);
    CGContextAddLineToPoint(context, 31.5, 45.5);
    CGContextClosePath(context);
    CGContextClip(context);
}

static void draw(CGContextRef context, CGImageRef image, unsigned variant, unsigned color) {
    memset(CGBitmapContextGetData(context), 0, PixelBytes);
    CGContextSaveGState(context);
    CGContextSetShouldAntialias(context, (variant & 1) == 0);
    CGContextSetInterpolationQuality(context, (variant & 2) ? kCGInterpolationNone : kCGInterpolationHigh);
    CGContextClipToRect(context, CGRectMake(variant & 4 ? 7 : 0, 0, 64, 48));
    if (variant & 8)
        triangle(context);
    CGContextTranslateCTM(context, variant & 16 ? 3.25 : 0, 0);
    CGContextClipToMask(context, CGRectMake(0, 0, 64, 48), image);
    if (variant & 32)
        triangle(context);
    if (variant & 64)
        CGContextClipToMask(context, CGRectMake(1, 2, 55, 41), image);
    CGContextSetRGBFillColor(context, color & 1 ? 0.8 : 0.2, 0.4, 0.7, 1);
    CGContextFillRect(context, CGRectMake(0, 0, 64, 48));
    CGContextRestoreGState(context);
}

int main(void) {
    unsigned char actual[PixelBytes], expected[PixelBytes];
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CGContextRef cached = CGBitmapContextCreate(actual, Width, Height, 8, Width * 4,
                                               rgb, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGContextRef reference = CGBitmapContextCreate(expected, Width, Height, 8, Width * 4,
                                                  rgb, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGImageRef image = snapshot(rgb);
    assert(cached && reference);
    CGContextSetInterpolationQuality(cached, kCGInterpolationHigh);
    CGContextSetInterpolationQuality(reference, kCGInterpolationHigh);

#ifdef POMLET_OWNED_CLIP
    originalReader = ((O2Image *)image)->_read_a8u;
    ((O2Image *)image)->_read_a8u = countRead;
    draw(cached, image, 0, 0);
    assert(reads > 0);
    reads = 0;
    draw(cached, image, 0, 1);
    assert(reads == 0 && "Identical snapshot clips must reuse coverage across fresh phases");
#endif

    unsigned variants[] = {0, 1, 2, 4, 8, 16, 32, 64, 12, 24, 48, 96};
    for (unsigned i = 0; i < sizeof(variants) / sizeof(*variants); i++) {
        for (unsigned repeat = 0; repeat < 2; repeat++) {
            CGImageRef fresh = snapshot(rgb);
            draw(cached, image, variants[i], repeat);
            draw(reference, fresh, variants[i], repeat);
            assert(memcmp(actual, expected, PixelBytes) == 0);
            if (i == 0) {
                unsigned covered = 0;
                for (unsigned pixel = 0; pixel < Width * Height; pixel++)
                    covered += actual[pixel * 4 + 3] > 0 && actual[pixel * 4 + 3] < 255;
                assert(covered > 0);
            }
            CGImageRelease(fresh);
        }
    }

#ifdef POMLET_OWNED_CLIP
    // Preserve Darling's existing reads from externally owned provider storage.
    unsigned char external[64];
    maskBytes(external, 17);
    CGDataProviderRef provider = CGDataProviderCreateWithData(NULL, external, sizeof(external), NULL);
    CGImageRef mutable = CGImageCreate(4, 4, 8, 32, 16, rgb, (CGBitmapInfo)kCGImageAlphaPremultipliedLast,
                                     provider, NULL, false, kCGRenderingIntentDefault);
    assert(provider && mutable);
    unsigned char beforeMutation[PixelBytes];
    for (unsigned pass = 0; pass < 2; pass++) {
        maskBytes(external, pass * 91 + 17);
        CGImageRef fresh = CGImageCreate(4, 4, 8, 32, 16, rgb, (CGBitmapInfo)kCGImageAlphaPremultipliedLast,
                                        provider, NULL, false, kCGRenderingIntentDefault);
        draw(cached, mutable, 0, pass);
        draw(reference, fresh, 0, pass);
        assert(memcmp(actual, expected, PixelBytes) == 0);
        if (pass == 0)
            memcpy(beforeMutation, actual, PixelBytes);
        else
            assert(memcmp(beforeMutation, actual, PixelBytes) != 0);
        CGImageRelease(fresh);
    }

    CGImageRelease(mutable);
    CGDataProviderRelease(provider);
    puts("CLIP SNAPSHOT owned coverage reuse and external mutation PASS");
#endif
    CGImageRelease(image);
    CGContextRelease(cached);
    CGContextRelease(reference);
    CGColorSpaceRelease(rgb);
    puts("CLIP SNAPSHOT pixels, paint, crop, order, transform and quality PASS");
    return 0;
}
