#import <CoreGraphics/CoreGraphics.h>
#include <assert.h>
#include <math.h>
#include <stdio.h>
#include <string.h>

#define WIDTH 96
#define HEIGHT 72
#define ROW_BYTES (WIDTH * 4)

static unsigned char pixels[ROW_BYTES * HEIGHT];

static CGImageRef makeMask(CGColorSpaceRef space) {
    static unsigned char bytes[8 * 6 * 4];
    for (unsigned y = 0; y < 6; y++) {
        for (unsigned x = 0; x < 8; x++) {
            unsigned char *pixel = bytes + (y * 8 + x) * 4;
            pixel[0] = 255;
            pixel[1] = pixel[2] = 0;
            pixel[3] = (x * 31 + y * 19) % 256;
        }
    }

    CGDataProviderRef provider = CGDataProviderCreateWithData(NULL, bytes, sizeof(bytes), NULL);
    CGImageRef image = CGImageCreate(8, 6, 8, 32, 32, space,
            kCGImageAlphaLast, provider, NULL, false, kCGRenderingIntentDefault);
    CGDataProviderRelease(provider);
    assert(image);
    return image;
}

static void render(CGColorSpaceRef space, CGImageRef mask, unsigned kind,
                   CGInterpolationQuality interpolation) {
    memset(pixels, 0, sizeof(pixels));
    CGContextRef context = CGBitmapContextCreate(pixels, WIDTH, HEIGHT, 8,
            ROW_BYTES, space, kCGImageAlphaPremultipliedLast);
    assert(context);
    CGContextSetRGBFillColor(context, 0.1, 0.2, 0.3, 1);
    CGContextFillRect(context, CGRectMake(0, 0, WIDTH, HEIGHT));
    CGContextSaveGState(context);
    CGContextSetInterpolationQuality(context, interpolation);

    CGAffineTransform transforms[] = {
        CGAffineTransformIdentity,
        CGAffineTransformMake(1.7, 0, 0, 0.8, 5.25, 7.75),
        CGAffineTransformMake(cos(0.4), sin(0.4), -sin(0.4), cos(0.4), 38.5, 8.25),
        CGAffineTransformMake(1, 0.25, -0.3, 1, 17.5, 9.75),
        CGAffineTransformMake(-1, 0, 0, 1, 75.5, 10.25),
        CGAffineTransformMake(1, 0, 0, 1, 500, 500),
        CGAffineTransformIdentity,
        CGAffineTransformMake(1, 1, 1, 1 + 1e-14, 5, 6)
    };
    CGContextConcatCTM(context, transforms[kind]);
    CGRect rect = kind == 6 ? CGRectMake(9, 8, 0, 0) : CGRectMake(9.25, 8.75, 27.5, 19.25);
    CGContextClipToMask(context, rect, mask);
    if (kind < 5) {
        CGContextSaveGState(context);
        CGContextClipToRect(context, CGRectMake(12, 10, 20, 15));
        CGContextClipToMask(context, CGRectMake(10, 9, 23, 18), mask);
        CGContextSetRGBFillColor(context, 1, 0, 0, 0.6);
        CGContextFillRect(context, CGRectMake(-100, -100, 400, 400));
        CGContextRestoreGState(context);
    }
    CGContextSetRGBFillColor(context, 0, 1, 0, 0.5);
    CGContextFillRect(context, CGRectMake(-100, -100, 400, 400));
    CGContextRestoreGState(context);

    unsigned changed = 0, unchanged = 0;
    for (unsigned index = 0; index < WIDTH * HEIGHT; index++) {
        unsigned char *pixel = pixels + index * 4;
        assert(pixel[3] == 255);
        if (pixel[1] > 55)
            changed++;
        else
            unchanged++;
    }
    if (kind < 5)
        assert(changed > 0 && unchanged > 0);
    if (kind == 5 || kind == 6)
        assert(changed == 0);
    CGContextRelease(context);
}

int main(int argc, const char **argv) {
    assert(argc <= 2);
    FILE *output = argc == 2 ? fopen(argv[1], "wb") : NULL;
    if (argc == 2)
        assert(output);

    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGImageRef mask = makeMask(space);
    for (unsigned interpolation = 0; interpolation < 2; interpolation++) {
        for (unsigned kind = 0; kind < 8; kind++) {
            render(space, mask, kind, interpolation ? kCGInterpolationLow : kCGInterpolationNone);
            if (output)
                assert(fwrite(pixels, 1, sizeof(pixels), output) == sizeof(pixels));
        }
    }

    if (output)
        assert(fclose(output) == 0);
    CGImageRelease(mask);
    CGColorSpaceRelease(space);
    fprintf(stderr, "MASK SAMPLING PIXELS PASS cases=16\n");
    return 0;
}
