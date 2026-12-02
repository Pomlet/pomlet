#import <CoreGraphics/CoreGraphics.h>
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#ifdef POMLET_OWNED_GRAY_SKIP
#import <Onyx2D/O2Image.h>
#endif

#define WIDTH 4
#define HEIGHT 2
#define STRIDE 12
static unsigned releasedProviders;

static void releaseBytes(void *info, const void *bytes, size_t count) {
    (void)info;
    (void)count;
    releasedProviders++;
    free((void *)bytes);
}

static CGImageRef makeSkipped(CGColorSpaceRef gray) {
    const unsigned char source[STRIDE * HEIGHT] = {
        32, 0, 96, 64, 160, 128, 224, 7, 11, 22, 33, 44,
        32, 255, 96, 1, 160, 23, 224, 129, 55, 66, 77, 88
    };
    unsigned char *bytes = malloc(sizeof(source));
    assert(bytes);
    memcpy(bytes, source, sizeof(source));
    CGDataProviderRef provider = CGDataProviderCreateWithData(NULL, bytes, sizeof(source), releaseBytes);
    assert(provider);
    CGImageRef image = CGImageCreate(WIDTH, HEIGHT, 8, 16, STRIDE, gray,
            (CGBitmapInfo)kCGImageAlphaNoneSkipLast, provider, NULL, false,
            kCGRenderingIntentRelativeColorimetric);
    CGDataProviderRelease(provider);
    if (!image) {
        fprintf(stderr, "GRAY SKIP image creation unsupported\n");
        return NULL;
    }
    assert(releasedProviders == 0);
    assert(CGImageGetAlphaInfo(image) == kCGImageAlphaNoneSkipLast);
    assert(CGImageGetBitmapInfo(image) == (CGBitmapInfo)kCGImageAlphaNoneSkipLast);
    assert(CGImageGetBitsPerComponent(image) == 8 && CGImageGetBitsPerPixel(image) == 16);
    assert(CGImageGetBytesPerRow(image) == STRIDE);
    assert(CGColorSpaceGetModel(CGImageGetColorSpace(image)) == kCGColorSpaceModelMonochrome);
    CFStringRef name = CGColorSpaceCopyName(CGImageGetColorSpace(image));
    assert(name && CFEqual(name, kCGColorSpaceGenericGrayGamma2_2));
    CFRelease(name);

    CFDataRef copied = CGDataProviderCopyData(CGImageGetDataProvider(image));
    assert(copied && CFDataGetLength(copied) == sizeof(source));
    assert(memcmp(CFDataGetBytePtr(copied), source, sizeof(source)) == 0);
    CFRelease(copied);
    return image;
}

static void draw(CGImageRef image, CGColorSpaceRef rgb, CGBlendMode mode,
                 unsigned char *pixels) {
    memset(pixels, 0, WIDTH * HEIGHT * 4);
    CGContextRef context = CGBitmapContextCreate(pixels, WIDTH, HEIGHT, 8,
            WIDTH * 4, rgb, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    assert(context);
    CGContextSetRGBFillColor(context, 0.25, 0.5, 0.75, 1);
    CGContextFillRect(context, CGRectMake(0, 0, WIDTH, HEIGHT));
    CGContextSetBlendMode(context, mode);
    CGContextSetInterpolationQuality(context, kCGInterpolationNone);
    CGContextDrawImage(context, CGRectMake(0, 0, WIDTH, HEIGHT), image);
    CGContextRelease(context);
}

#ifdef POMLET_OWNED_GRAY_SKIP
static void shortProvider(CGColorSpaceRef gray) {
    const unsigned char shortBytes[] = {32, 0, 96, 64, 160, 128, 224, 7};
    CGDataProviderRef provider = CGDataProviderCreateWithData(NULL, shortBytes, sizeof(shortBytes), NULL);
    CGImageRef image = CGImageCreate(WIDTH, HEIGHT, 8, 16, STRIDE, gray,
            (CGBitmapInfo)kCGImageAlphaNoneSkipLast, provider, NULL, false,
            kCGRenderingIntentRelativeColorimetric);
    assert(image);
    CGDataProviderRelease(provider);
    O2Image *owned = (O2Image *)image;
    O2argb8u span[WIDTH];
    memset(span, 255, sizeof(span));
    assert(owned->_read_argb8u(owned, 0, 1, span, WIDTH) == NULL);
    for (unsigned x = 0; x < WIDTH; x++)
        assert(span[x].r == 0 && span[x].g == 0 && span[x].b == 0 && span[x].a == 0);
    memset(span, 255, sizeof(span));
    assert(owned->_read_argb8u(owned, -1, 0, span, WIDTH) == NULL);
    for (unsigned x = 0; x < WIDTH; x++)
        assert(span[x].r == 0 && span[x].g == 0 && span[x].b == 0 && span[x].a == 0);
    CGImageRelease(image);
}
#endif

int main(void) {
    CGColorSpaceRef gray = CGColorSpaceCreateWithName(kCGColorSpaceGenericGrayGamma2_2);
    CGColorSpaceRef rgb = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    assert(gray && rgb);
    CGImageRef image = makeSkipped(gray);
    if (!image)
        return 21;
    CGImageRef copy = CGImageCreateCopy(image);
    assert(copy);
    CGImageRelease(image);
    assert(releasedProviders == 0);

    const unsigned char referenceBytes[] = {32, 96, 160, 224, 32, 96, 160, 224};
    CGDataProviderRef provider = CGDataProviderCreateWithData(NULL, referenceBytes, sizeof(referenceBytes), NULL);
    CGImageRef reference = CGImageCreate(WIDTH, HEIGHT, 8, 8, WIDTH, gray,
            (CGBitmapInfo)kCGImageAlphaNone, provider, NULL, false,
            kCGRenderingIntentRelativeColorimetric);
    assert(reference);
    CGDataProviderRelease(provider);
    unsigned char expected[WIDTH * HEIGHT * 4], actual[sizeof(expected)], normal[sizeof(expected)];
    draw(reference, rgb, kCGBlendModeCopy, expected);
    draw(copy, rgb, kCGBlendModeCopy, actual);
    draw(copy, rgb, kCGBlendModeNormal, normal);
    assert(memcmp(actual, expected, sizeof(actual)) == 0);
    assert(memcmp(normal, expected, sizeof(normal)) == 0);
    for (unsigned index = 0; index < WIDTH * HEIGHT; index++) {
        assert(actual[index * 4 + 3] == 255);
        assert(actual[index * 4] == actual[index * 4 + 1]);
        assert(actual[index * 4] == actual[index * 4 + 2]);
    }
    CGImageRelease(reference);
    CGImageRelease(copy);
#ifdef POMLET_OWNED_GRAY_SKIP
    shortProvider(gray);
    fprintf(stderr, "GRAY SKIP SHORT PROVIDER PASS\n");
#endif
    assert(releasedProviders == 1);
    CGColorSpaceRelease(rgb);
    CGColorSpaceRelease(gray);
    fprintf(stderr, "GRAY SKIP IMAGE PASS metadata/provider/copy/non255padding/copy+normal/opaque\n");
    return 0;
}
