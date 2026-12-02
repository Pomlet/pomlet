#import <CoreGraphics/CoreGraphics.h>
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#ifdef POMLET_OWNED_MASK_ROWS
#import <Onyx2D/O2Image.h>
static unsigned decoderCalls;
static unsigned maximumRead;
static uint8_t borrowedBytes[4096];

static uint8_t *borrowedAlpha(O2Image *image, int x, int y, uint8_t *buffer, int length) {
    (void)buffer;
    assert(x >= 0 && y >= 0 && length > 0 && length <= 4096);
    assert(x + length <= O2ImageGetWidth(image) && y < O2ImageGetHeight(image));
    decoderCalls++;
    if ((unsigned)length > maximumRead)
        maximumRead = length;
    for (int index = 0; index < length; index++)
        borrowedBytes[index] = ((x + index) * 19 + y * 47) % 256;
    return borrowedBytes;
}
#endif

#define WIDTH 48
#define HEIGHT 12
static unsigned char pixels[WIDTH * HEIGHT * 4];

static void releaseBytes(void *info, const void *data, size_t size) {
    (void)info;
    (void)size;
    free((void *)data);
}

static CGImageRef makeImage(CGColorSpaceRef space, unsigned width, int gray) {
    unsigned stride = width * (gray ? 1 : 4);
    unsigned char *bytes = malloc(stride * 3);
    assert(bytes);
    for (unsigned y = 0; y < 3; y++) {
        for (unsigned x = 0; x < width; x++) {
            unsigned char alpha = (x * 19 + y * 47) % 256;
            unsigned char *pixel = bytes + y * stride + x * (gray ? 1 : 4);
            if (gray)
                pixel[0] = alpha;
            else {
                pixel[0] = 255;
                pixel[1] = pixel[2] = 0;
                pixel[3] = alpha;
            }
        }
    }

    CGDataProviderRef provider = CGDataProviderCreateWithData(NULL, bytes, stride * 3, releaseBytes);
    assert(provider);
    CGImageRef image = gray ? CGImageMaskCreate(width, 3, 8, 8, stride, provider, NULL, false)
                           : CGImageCreate(width, 3, 8, 32, stride, space,
                                   kCGImageAlphaLast, provider, NULL, false, kCGRenderingIntentDefault);
    CGDataProviderRelease(provider);
    assert(image);
#ifdef POMLET_OWNED_MASK_ROWS
    ((O2Image *)image)->_read_a8u = borrowedAlpha;
#endif
    return image;
}

static void render(CGColorSpaceRef space, CGImageRef image, int reflected,
                   CGInterpolationQuality interpolation) {
    memset(pixels, 0, sizeof(pixels));
    CGContextRef context = CGBitmapContextCreate(pixels, WIDTH, HEIGHT, 8,
            WIDTH * 4, space, kCGImageAlphaPremultipliedLast);
    assert(context);
    CGContextSetRGBFillColor(context, 0.125, 0.25, 0.5, 1);
    CGContextFillRect(context, CGRectMake(0, 0, WIDTH, HEIGHT));
    CGContextSetInterpolationQuality(context, interpolation);
    if (reflected)
        CGContextConcatCTM(context, CGAffineTransformMake(-1, 0, 0, -1, WIDTH, HEIGHT));
    CGContextClipToMask(context, CGRectMake(3.25, 1.25, 35.5, 8.5), image);
    CGContextSetRGBFillColor(context, 1, 0, 0, 0.75);
    CGContextFillRect(context, CGRectMake(0, 0, WIDTH, HEIGHT));

    unsigned changed = 0, unchanged = 0;
    for (unsigned index = 0; index < WIDTH * HEIGHT; index++) {
        const unsigned char *pixel = pixels + index * 4;
        assert(pixel[3] == 255);
        if (pixel[0] > 40)
            changed++;
        else
            unchanged++;
    }
    assert(changed > 0 && unchanged > 0);
    CGContextRelease(context);
}

int main(int argc, const char **argv) {
    assert(argc <= 3);
    FILE *output = argc >= 2 ? fopen(argv[1], "wb") : NULL;
    if (argc >= 2)
        assert(output);
    int expectRows = argc == 3;
    if (expectRows)
        assert(strcmp(argv[2], "expect-rows") == 0);

    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    const unsigned widths[] = {4, 4096, 4097};
    for (unsigned sample = 0; sample < 3; sample++) {
        for (int gray = 0; gray < 2; gray++) {
            CGImageRef image = makeImage(space, widths[sample], gray);
            for (int reflected = 0; reflected < 2; reflected++) {
                for (int linear = 0; linear < 2; linear++) {
#ifdef POMLET_OWNED_MASK_ROWS
                    decoderCalls = maximumRead = 0;
#endif
                    render(space, image, reflected, linear ? kCGInterpolationLow : kCGInterpolationNone);
#ifdef POMLET_OWNED_MASK_ROWS
                    assert(decoderCalls > 0);
                    if (expectRows)
                        assert(maximumRead == (widths[sample] <= 4096 ? widths[sample] : 1));
                    fprintf(stderr, "MASK ROW decoder width=%u gray=%d reflected=%d linear=%d calls=%u maxread=%u\n",
                            widths[sample], gray, reflected, linear, decoderCalls, maximumRead);
#else
                    assert(!expectRows);
#endif
                    if (output)
                        assert(fwrite(pixels, 1, sizeof(pixels), output) == sizeof(pixels));
                }
            }
            CGImageRelease(image);
        }
    }

    if (output)
        assert(fclose(output) == 0);
    CGColorSpaceRelease(space);
    fprintf(stderr, "MASK ROW PIXELS PASS cases=24\n");
    return 0;
}
