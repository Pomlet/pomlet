#import <CoreGraphics/CoreGraphics.h>
#include <assert.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/time.h>

#ifndef MASK_WIDTH
#define MASK_WIDTH 256
#endif
#ifndef MASK_HEIGHT
#define MASK_HEIGHT 192
#endif
#define WIDTH (MASK_WIDTH + 16)
#define HEIGHT (MASK_HEIGHT + 16)
#define BYTE_COUNT (WIDTH * HEIGHT * 4)

static CGImageRef makeMask(CGColorSpaceRef space, unsigned seed) {
    unsigned char bytes[MASK_WIDTH * MASK_HEIGHT * 4];
    for (unsigned y = 0; y < MASK_HEIGHT; y++) {
        for (unsigned x = 0; x < MASK_WIDTH; x++) {
            unsigned char *pixel = bytes + (y * MASK_WIDTH + x) * 4;
            pixel[0] = pixel[1] = pixel[2] = 0;
            pixel[3] = (x * 19 + y * 47 + seed) % 251;
        }
    }
    CFDataRef data = CFDataCreate(NULL, bytes, sizeof(bytes));
    assert(data);
    CGDataProviderRef provider = CGDataProviderCreateWithCFData(data);
    CFRelease(data);
    assert(provider);
    CGImageRef result = CGImageCreate(MASK_WIDTH, MASK_HEIGHT, 8, 32,
            MASK_WIDTH * 4, space, kCGImageAlphaPremultipliedLast,
            provider, NULL, false, kCGRenderingIntentDefault);
    CGDataProviderRelease(provider);
    assert(result);
    return result;
}

static void render(unsigned char *bytes, CGColorSpaceRef space,
                   CGImageRef first, CGImageRef second,
                   CGAffineTransform transform, CGInterpolationQuality quality) {
    memset(bytes, 0, BYTE_COUNT);
    CGContextRef context = CGBitmapContextCreate(bytes, WIDTH, HEIGHT, 8,
            WIDTH * 4, space, kCGImageAlphaPremultipliedLast);
    assert(context);
    CGContextSetInterpolationQuality(context, quality);
    CGContextConcatCTM(context, transform);
    CGRect rect = CGRectMake(8, 8, MASK_WIDTH, MASK_HEIGHT);
    CGContextClipToMask(context, rect, first);
    CGContextSaveGState(context);
    CGContextClipToRect(context, CGRectMake(13, 15, MASK_WIDTH - 8, MASK_HEIGHT - 9));
    CGContextClipToMask(context, rect, second);
    CGContextSetRGBFillColor(context, 1, 0.25, 0.5, 0.75);
    CGContextFillRect(context, CGRectMake(-WIDTH, -HEIGHT, WIDTH * 3, HEIGHT * 3));
    CGContextRestoreGState(context);
    CGContextSetRGBFillColor(context, 0.25, 0.5, 1, 0.5);
    CGContextFillRect(context, CGRectMake(-WIDTH, -HEIGHT, WIDTH * 3, HEIGHT * 3));
    CGContextRelease(context);
}

static double seconds(void) {
    struct timeval value;
    int result = gettimeofday(&value, NULL);
    assert(result == 0);
    return value.tv_sec + value.tv_usec / 1000000.0;
}

int main(int argc, const char **argv) {
    assert(argc <= 3);
    FILE *dump = argc >= 2 ? fopen(argv[1], "wb") : NULL;
    assert(argc < 2 || dump);
    unsigned repeats = argc == 3 ? (unsigned)strtoul(argv[2], NULL, 10) : 0;
    assert(repeats <= 1000);
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGImageRef first = makeMask(space, 31), second = makeMask(space, 113);
    unsigned char *nearest = malloc(BYTE_COUNT), *linear = malloc(BYTE_COUNT);
    assert(nearest && linear);
    CGAffineTransform transforms[] = {
        CGAffineTransformIdentity,
        CGAffineTransformMake(1, 0, 0, 1, 2, 3),
        CGAffineTransformMake(-1, 0, 0, 1, WIDTH, 0),
        CGAffineTransformMake(1, 0, 0, -1, 0, HEIGHT),
        CGAffineTransformMake(-1, 0, 0, -1, WIDTH, HEIGHT),
        CGAffineTransformMake(0, 1, -1, 0, WIDTH, 0),
        CGAffineTransformMake(1, 0, 0, 1, 0.25, 0.25),
        CGAffineTransformMake(nextafter(1.0, 2.0), 0, 0, 1, 0, 0),
        CGAffineTransformMake(1, 0, 0, 1, -33, -29),
        CGAffineTransformMake(1, 0, 0, 1, WIDTH - 20, HEIGHT - 20),
        CGAffineTransformMake(1, 0, 0, -1, -15, HEIGHT + 9)
    };
    const unsigned count = sizeof(transforms) / sizeof(transforms[0]);
    for (unsigned index = 0; index < count; index++) {
        render(nearest, space, first, second, transforms[index], kCGInterpolationNone);
        render(linear, space, first, second, transforms[index], kCGInterpolationLow);
        if (index < 6 || index >= 8)
            assert(memcmp(nearest, linear, BYTE_COUNT) == 0);
        if (index == 6)
            assert(memcmp(nearest, linear, BYTE_COUNT) != 0);
        unsigned ink = 0, clear = 0;
        for (unsigned pixel = 0; pixel < WIDTH * HEIGHT; pixel++) {
            ink += linear[pixel * 4 + 3] != 0;
            clear += linear[pixel * 4 + 3] == 0;
        }
        assert(ink && clear);
        if (dump) {
            assert(fwrite(nearest, 1, BYTE_COUNT, dump) == BYTE_COUNT);
            assert(fwrite(linear, 1, BYTE_COUNT, dump) == BYTE_COUNT);
        }
    }
    if (dump)
        assert(fclose(dump) == 0);
    if (repeats) {
        double started = seconds();
        for (unsigned index = 0; index < repeats; index++)
            render(linear, space, first, second, transforms[0], kCGInterpolationLow);
        printf("MASK PIXEL CENTER elapsed=%.6f repeats=%u\n", seconds() - started, repeats);
    }
    free(nearest);
    free(linear);
    CGImageRelease(first);
    CGImageRelease(second);
    CGColorSpaceRelease(space);
    printf("MASK PIXEL CENTERS PASS cases=%u nested-mask-and-restore\n", count * 2);
    return 0;
}
