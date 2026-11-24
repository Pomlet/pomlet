#import <CoreGraphics/CoreGraphics.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>

static void checkCrop(CGImageRef image, const unsigned char *pixels, CGRect rect,
        size_t x, size_t y, size_t width, size_t height) {
    CGImageRef crop = CGImageCreateWithImageInRect(image, rect);
    assert(crop);
    assert(CGImageGetWidth(crop) == width && CGImageGetHeight(crop) == height);

    CFDataRef data = CGDataProviderCopyData(CGImageGetDataProvider(crop));
    assert(data && CFDataGetLength(data) == width * height * 4);
    for (size_t row = 0; row < height; ++row)
        assert(memcmp(CFDataGetBytePtr(data) + row * width * 4,
                pixels + (y + row) * 16 + x * 4, width * 4) == 0);

    CFRelease(data);
    CGImageRelease(crop);
}

int main(void) {
    unsigned char pixels[4 * 3 * 4];
    for (unsigned i = 0; i < sizeof(pixels); ++i)
        pixels[i] = i;

    CGDataProviderRef provider = CGDataProviderCreateWithData(NULL, pixels, sizeof(pixels), NULL);
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CGImageRef image = CGImageCreate(4, 3, 8, 32, 16, rgb,
            (CGBitmapInfo)kCGImageAlphaPremultipliedLast, provider, NULL, false,
            kCGRenderingIntentDefault);
    assert(image);

    checkCrop(image, pixels, CGRectMake(1, 1, 2, 2), 1, 1, 2, 2);
    checkCrop(image, pixels, CGRectMake(-1, -1, 3, 3), 0, 0, 2, 2);
    checkCrop(image, pixels, CGRectMake(3, 2, 2, 2), 3, 2, 1, 1);
    checkCrop(image, pixels, CGRectMake(0.2, 0.2, 1.2, 1.2), 0, 0, 2, 2);

    assert(CGImageCreateWithImageInRect(image, CGRectMake(4, 0, 1, 3)) == NULL);
    assert(CGImageCreateWithImageInRect(image, CGRectMake(0, 3, 4, 1)) == NULL);
    CGImageRelease(image);
    CGColorSpaceRelease(rgb);
    CGDataProviderRelease(provider);

    puts("IMAGE CROP valid pixels passed; checking null source");
    fflush(stdout);
    assert(CGImageCreateWithImageInRect(NULL, CGRectMake(0, 0, 8, 8)) == NULL);
    puts("IMAGE CROP PASS pixels, clipped bounds, empty intersection and null source");
    return 0;
}
