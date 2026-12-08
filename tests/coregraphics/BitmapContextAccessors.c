#include <CoreGraphics/CoreGraphics.h>
#include <assert.h>
#include <stdio.h>

// Apps rebuild an image over a context's pixels from the context's own properties.
static void check(CGBitmapInfo info, size_t bitsPerPixel) {
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(NULL, 81, 44, 8, 0, rgb, info);
    assert(context != NULL);
    assert(CGBitmapContextGetBitsPerPixel(context) == bitsPerPixel);

    size_t bytesPerRow = CGBitmapContextGetBytesPerRow(context);
    CGDataProviderRef provider = CGDataProviderCreateWithData(NULL, CGBitmapContextGetData(context),
                                                              bytesPerRow * 44, NULL);
    CGImageRef image = CGImageCreate(81, 44, CGBitmapContextGetBitsPerComponent(context),
                                     CGBitmapContextGetBitsPerPixel(context), bytesPerRow,
                                     CGBitmapContextGetColorSpace(context), CGBitmapContextGetBitmapInfo(context),
                                     provider, NULL, true, kCGRenderingIntentDefault);
    assert(image != NULL);

    CGImageRelease(image);
    CGDataProviderRelease(provider);
    CGContextRelease(context);
    CGColorSpaceRelease(rgb);
}

int main(void) {
    check(kCGImageAlphaNoneSkipFirst | kCGBitmapByteOrder32Big, 32);
    check(kCGImageAlphaNoneSkipLast, 32);
    check(kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little, 32);

    // Apps pass a context that failed to be created on to the accessors.
    assert(CGBitmapContextCreateImage(NULL) == NULL);
    assert(CGBitmapContextGetWidth(NULL) == 0 && CGBitmapContextGetBitsPerPixel(NULL) == 0);
    assert(CGBitmapContextGetData(NULL) == NULL);

    printf("Bitmap context accessors: PASS\n");
    return 0;
}
