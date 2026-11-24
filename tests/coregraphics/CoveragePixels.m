#import <CoreGraphics/CoreGraphics.h>
#include <assert.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define WIDTH 32
#define HEIGHT 8
static unsigned char pixels[WIDTH * HEIGHT * 4];

static CGContextRef makeContext(CGColorSpaceRef space) {
    for (unsigned index = 0; index < WIDTH * HEIGHT; index++) {
        unsigned char *pixel = pixels + index * 4;
        pixel[0] = 17;
        pixel[1] = 31;
        pixel[2] = 63;
        pixel[3] = 255;
    }

    CGContextRef context = CGBitmapContextCreate(pixels, WIDTH, HEIGHT, 8,
            WIDTH * 4, space, kCGImageAlphaPremultipliedLast);
    assert(context);
    CGContextSetShouldAntialias(context, true);
    CGContextSetInterpolationQuality(context, kCGInterpolationNone);
    return context;
}

static void requireConstant(const char *label) {
    for (unsigned index = 0; index < WIDTH * HEIGHT; index++) {
        const unsigned char *pixel = pixels + index * 4;
        if (pixel[0] != 17 || pixel[1] != 31 || pixel[2] != 63 || pixel[3] != 255)
            fprintf(stderr, "%s pixel=%u rgba=%u,%u,%u,%u\n", label, index,
                    pixel[0], pixel[1], pixel[2], pixel[3]);
        assert(pixel[0] == 17 && pixel[1] == 31 && pixel[2] == 63 && pixel[3] == 255);
    }
}

static void fractionalPath(CGContextRef context) {
    CGContextBeginPath(context);
    CGContextMoveToPoint(context, 2.25, 1.25);
    CGContextAddLineToPoint(context, 29.5, 2.75);
    CGContextAddLineToPoint(context, 9.75, 6.5);
    CGContextClosePath(context);
    CGContextFillPath(context);
}

int main(void) {
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    const unsigned char bytes[] = {255, 0, 0, 0, 255, 0, 0, 64,
                                  255, 0, 0, 128, 255, 0, 0, 255};
    CGDataProviderRef provider = CGDataProviderCreateWithData(NULL, bytes, sizeof(bytes), NULL);
    CGImageRef mask = CGImageCreate(4, 1, 8, 32, 16, space,
            kCGImageAlphaLast, provider, NULL, false, kCGRenderingIntentDefault);
    assert(mask);

    CGContextRef context = makeContext(space);
    CGContextSetBlendMode(context, kCGBlendModeSourceIn);
    CGContextSetRGBFillColor(context, 17.0 / 255, 31.0 / 255, 63.0 / 255, 1);
    fractionalPath(context);
    requireConstant("unmasked-source-in");
    CGContextRelease(context);

    context = makeContext(space);
    CGContextSetBlendMode(context, kCGBlendModeSourceIn);
    CGContextClipToMask(context, CGRectMake(0, 0, WIDTH, HEIGHT), mask);
    CGContextSetRGBFillColor(context, 17.0 / 255, 31.0 / 255, 63.0 / 255, 1);
    CGContextFillRect(context, CGRectMake(0, 0, WIDTH, HEIGHT));
    requireConstant("masked-source-in");
    CGContextRelease(context);

    context = makeContext(space);
    CGContextClipToMask(context, CGRectMake(0, 0, WIDTH, HEIGHT), mask);
    CGContextSetRGBFillColor(context, 1, 0, 0, 0.5);
    CGContextFillRect(context, CGRectMake(0, 0, WIDTH, HEIGHT));
    const unsigned alphas[] = {0, 64, 128, 255};
    for (unsigned part = 0; part < 4; part++) {
        const unsigned char *pixel = pixels + (3 * WIDTH + part * 8 + 4) * 4;
        double alpha = 0.5 * alphas[part] / 255;
        const unsigned background[] = {17, 31, 63};
        const unsigned source[] = {255, 0, 0};
        assert(pixel[3] == 255);
        for (unsigned channel = 0; channel < 3; channel++) {
            int expected = (int)floor(background[channel] * (1 - alpha) + source[channel] * alpha + 0.5);
            assert(abs((int)pixel[channel] - expected) <= 1);
        }
    }
    CGContextRelease(context);

    CGImageRelease(mask);
    CGDataProviderRelease(provider);
    CGColorSpaceRelease(space);
    fprintf(stderr, "COVERAGE PIXELS PASS constant=exact opaque-alpha=255 colors=nearest-within-1\n");
    return 0;
}
