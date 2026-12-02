#import <CoreGraphics/CoreGraphics.h>
#include <assert.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static void render(CGColorSpaceRef graySpace, CGColorSpaceRef rgbSpace,
                   const unsigned char *bytes, size_t count, CGImageAlphaInfo alpha) {
    size_t channels = alpha == kCGImageAlphaNone ? 1 : 2;
    CGDataProviderRef provider = CGDataProviderCreateWithData(NULL, bytes, count * channels, NULL);
    CGImageRef image = CGImageCreate(count, 1, 8, channels * 8, count * channels,
        graySpace, alpha, provider, NULL, false, kCGRenderingIntentRelativeColorimetric);
    assert(image != NULL);
    CGDataProviderRelease(provider);
    CFDataRef sourceBytes = CGDataProviderCopyData(CGImageGetDataProvider(image));
    assert(sourceBytes != NULL && CFDataGetLength(sourceBytes) == count * channels);
    assert(memcmp(CFDataGetBytePtr(sourceBytes), bytes, count * channels) == 0);
    CFRelease(sourceBytes);
    unsigned char pixels[64] = {0};
    assert(count <= 16);
    CGContextRef context = CGBitmapContextCreate(pixels, count, 1, 8, count * 4,
        rgbSpace, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    assert(context != NULL);
    CGContextSetBlendMode(context, kCGBlendModeCopy);
    CGContextSetInterpolationQuality(context, kCGInterpolationNone);
    CGContextDrawImage(context, CGRectMake(0, 0, count, 1), image);
    for (size_t i = 0; i < count; i++) {
        unsigned char a = channels == 1 ? 255 : bytes[i * channels + 1];
        unsigned char expected = alpha == kCGImageAlphaLast
            ? (unsigned char)lround(bytes[i * channels] * a / 255.0)
            : bytes[i * channels];
        printf("GRAY alpha=%u sample=%zu source=%u/%u rgb=%u/%u/%u/%u expected=%u\n",
            alpha, i, bytes[i * channels], a, pixels[4*i], pixels[4*i+1], pixels[4*i+2], pixels[4*i+3], expected);
        for (int c = 0; c < 3; c++) assert(pixels[4*i+c] == expected);
        assert(pixels[4*i+3] == a);
    }
    CGImageRef copy = CGImageCreateCopy(image);
    assert(copy != NULL);
    CGImageRelease(image);
    assert(CGColorSpaceGetModel(CGImageGetColorSpace(copy)) == kCGColorSpaceModelMonochrome);
    CGImageRelease(copy);
    CGContextRelease(context);
}

static void identity(CGColorSpaceRef space, const unsigned char *bytes,
                     size_t count, CGImageAlphaInfo alpha) {
    size_t channels = alpha == kCGImageAlphaNone ? 1 : 2;
    assert(count * channels <= 32);
    CGDataProviderRef provider = CGDataProviderCreateWithData(NULL, bytes, count * channels, NULL);
    CGImageRef image = CGImageCreate(count, 1, 8, channels * 8, count * channels,
        space, alpha, provider, NULL, false, kCGRenderingIntentRelativeColorimetric);
    assert(image != NULL);
    CGDataProviderRelease(provider);
    unsigned char output[32] = {0};
    CGContextRef context = CGBitmapContextCreate(output, count, 1, 8, count * channels, space, alpha);
    assert(context != NULL);
    CGContextSetBlendMode(context, kCGBlendModeCopy);
    CGContextSetInterpolationQuality(context, kCGInterpolationNone);
    CGContextDrawImage(context, CGRectMake(0, 0, count, 1), image);
    assert(memcmp(output, bytes, count * channels) == 0);
    printf("GRAY IDENTITY alpha=%u bytes=%zu PASS\n", alpha, count * channels);
    CGContextRelease(context);
    CGImageRelease(image);
}

int main(void) {
    assert(CGColorSpaceCreateWithName(CFSTR("pomlet-unsupported-color-space")) == NULL);
    CGColorSpaceRef gray = CGColorSpaceCreateWithName(kCGColorSpaceGenericGrayGamma2_2);
    assert(gray != NULL);
    assert(CGColorSpaceGetModel(gray) == kCGColorSpaceModelMonochrome);
    assert(CGColorSpaceGetNumberOfComponents(gray) == 1);
    CFStringRef name = CGColorSpaceCopyName(gray);
    assert(name != NULL && CFEqual(name, kCGColorSpaceGenericGrayGamma2_2));
    CFRelease(name);
    CGColorSpaceRef owned = CGColorSpaceRetain(gray);
    CGColorSpaceRelease(gray);
    CGColorSpaceRef rgb = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    assert(rgb != NULL);
    const unsigned char opaque[] = {0, 8, 16, 32, 64, 128, 192, 255};
    const unsigned char straight[] = {32, 128, 128, 128, 192, 128};
    const unsigned char premultiplied[] = {16, 128, 64, 128, 96, 128, 0, 0};
    render(owned, rgb, opaque, sizeof(opaque), kCGImageAlphaNone);
    render(owned, rgb, straight, sizeof(straight)/2, kCGImageAlphaLast);
    render(owned, rgb, premultiplied, sizeof(premultiplied)/2, kCGImageAlphaPremultipliedLast);
    identity(owned, opaque, sizeof(opaque), kCGImageAlphaNone);
    identity(owned, premultiplied, sizeof(premultiplied)/2, kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(rgb);
    CGColorSpaceRelease(owned);
    puts("NAMED GRAY NAME MODEL COMPONENTS OWNERSHIP G8 GA88 ENCODED IMAGE PIXELS IDENTITY PASS");
    return 0;
}
