#import <CoreGraphics/CoreGraphics.h>
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#ifdef POMLET_OWNED_MASK_SPANS
#import <Onyx2D/O2Image.h>
#import <objc/runtime.h>

static uint8_t borrowedBytes[512];
static O2ImageFunction_read_a8u sourceReader, previousReader;
static unsigned previousCalls, previousMaximum;
static CGContextRef watchedContext;
static int previousWatching;

static void watchPrevious(CGContextRef context);

static uint8_t *readSource(O2Image *image, int x, int y, uint8_t *span, int length) {
    (void)span;
    if (!previousWatching) {
        watchPrevious(watchedContext);
        previousWatching = 1;
    }
    assert(length > 0 && length <= sizeof(borrowedBytes));
    uint8_t *direct = sourceReader(image, x, y, borrowedBytes, length);
    if (direct && direct != borrowedBytes)
        memcpy(borrowedBytes, direct, length);
    return borrowedBytes;
}

static uint8_t *readPrevious(O2Image *image, int x, int y, uint8_t *span, int length) {
    (void)span;
    assert(length > 0 && length <= sizeof(borrowedBytes));
    previousCalls++;
    if ((unsigned)length > previousMaximum)
        previousMaximum = length;
    uint8_t *direct = previousReader(image, x, y, borrowedBytes, length);
    if (direct && direct != borrowedBytes)
        memcpy(borrowedBytes, direct, length);
    return borrowedBytes;
}

static void watchPrevious(CGContextRef context) {
    Ivar clipIvar = class_getInstanceVariable(object_getClass((id)context), "_clipContext");
    assert(clipIvar);
    id clip = object_getIvar((id)context, clipIvar);
    assert(clip);
    Ivar surfaceIvar = class_getInstanceVariable(object_getClass(clip), "_surface");
    assert(surfaceIvar);
    O2Image *previous = object_getIvar(clip, surfaceIvar);
    assert(previous);
    previousReader = previous->_read_a8u;
    previous->_read_a8u = readPrevious;
    previousCalls = previousMaximum = 0;
}
#endif

static CGImageRef makeMask(CGColorSpaceRef rgb, unsigned width, unsigned height, unsigned seed, int imageMask) {
    unsigned char *bytes = malloc(width * height * 4);
    assert(bytes);
    for (unsigned y = 0; y < height; y++) {
        for (unsigned x = 0; x < width; x++) {
            if (imageMask) {
                bytes[y * width + x] = (x * 19 + y * 47 + seed) % 256;
                continue;
            }
            unsigned char *pixel = bytes + (y * width + x) * 4;
            pixel[0] = pixel[1] = pixel[2] = 0;
            pixel[3] = (x * 19 + y * 47 + seed) % 256;
        }
    }
    CFDataRef data = CFDataCreate(NULL, bytes, width * height * (imageMask ? 1 : 4));
    free(bytes);
    assert(data);
    CGDataProviderRef provider = CGDataProviderCreateWithCFData(data);
    CFRelease(data);
    assert(provider);
    CGImageRef image = imageMask ? CGImageMaskCreate(width, height, 8, 8, width,
            provider, NULL, false) : CGImageCreate(width, height, 8, 32, width * 4, rgb,
            (CGBitmapInfo)kCGImageAlphaPremultipliedLast, provider, NULL, false,
            kCGRenderingIntentDefault);
    CGDataProviderRelease(provider);
    assert(image);
    return image;
}

int main(int argc, const char **argv) {
    assert(argc <= 3);
    FILE *dump = argc >= 2 ? fopen(argv[1], "wb") : NULL;
    assert(argc < 2 || dump);
    int expectSpans = argc == 3;
    assert(!expectSpans || strcmp(argv[2], "expect-spans") == 0);
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    assert(rgb);
    const unsigned widths[] = {255, 256, 257};
    const unsigned height = 5;
    unsigned cases = 0;
    for (unsigned sample = 0; sample < 6; sample++) {
        unsigned width = widths[sample % 3];
        int imageMask = sample >= 3;
        for (int transform = 0; transform < 3; transform++) {
            for (int linear = 0; linear < 2; linear++) {
                cases++;
                size_t count = width * height * 4;
                unsigned char *pixels = calloc(1, count);
                assert(pixels);
                CGContextRef context = CGBitmapContextCreate(pixels, width, height,
                        8, width * 4, rgb, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
                assert(context);
                CGRect bounds = CGRectMake(0, 0, width, height);
                CGContextSetRGBFillColor(context, 0.125, 0.25, 0.5, 1);
                CGContextFillRect(context, bounds);
                CGContextSetInterpolationQuality(context,
                        linear ? kCGInterpolationLow : kCGInterpolationNone);
                CGImageRef first = makeMask(rgb, width, height, 31, imageMask);
                CGImageRef second = makeMask(rgb, width, height, 113, imageMask);
                CGContextClipToMask(context, bounds, first);
#ifdef POMLET_OWNED_MASK_SPANS
                watchedContext = context;
                previousWatching = 0;
                previousCalls = previousMaximum = 0;
                sourceReader = ((O2Image *)second)->_read_a8u;
                ((O2Image *)second)->_read_a8u = readSource;
#endif
                if (transform == 1)
                    CGContextConcatCTM(context, CGAffineTransformMake(-1, 0, 0, -1, width, height));
                else if (transform == 2)
                    CGContextConcatCTM(context, CGAffineTransformMake(1, 0, 0.25, 1, -0.5, 0));
                CGContextClipToMask(context, bounds, second);
#ifdef POMLET_OWNED_MASK_SPANS
                assert(previousCalls > 0);
                if (expectSpans) {
                    assert(previousMaximum <= 256);
                    if (transform == 0) {
                        assert(previousMaximum == (width < 256 ? width : 256));
                        // The first source callback observes the replay-created previous
                        // surface after the candidate's initial chunk read.
                        assert(previousCalls == height * ((width + 255) / 256) - 1);
                    }
                }
                fprintf(stderr, "MASK SPAN width=%u mask=%d transform=%d linear=%d previous-calls=%u maxread=%u\n",
                        width, imageMask, transform, linear, previousCalls, previousMaximum);
#else
                assert(!expectSpans);
#endif
                CGContextSetRGBFillColor(context, 1, 0, 0, 0.75);
                CGContextFillRect(context, bounds);
                unsigned changed = 0, unchanged = 0;
                for (unsigned index = 0; index < width * height; index++) {
                    assert(pixels[index * 4 + 3] == 255);
                    if (pixels[index * 4] > 40)
                        changed++;
                    else
                        unchanged++;
                }
                assert(changed && unchanged);
                if (dump)
                    assert(fwrite(pixels, 1, count, dump) == count);
                CGContextRelease(context);
                CGImageRelease(first);
                CGImageRelease(second);
                free(pixels);
            }
        }
    }
    CGColorSpaceRelease(rgb);
    if (dump)
        assert(fclose(dump) == 0);
    fprintf(stderr, "MASK SPAN PIXELS PASS cases=%u\n", cases);
    return 0;
}
