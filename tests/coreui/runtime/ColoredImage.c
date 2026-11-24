#include <CoreGraphics/CoreGraphics.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>

int main(void)
{
    const unsigned char rgba[] = { 240, 17, 51, 255, 21, 190, 73, 255 };
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    assert(space);

    for (unsigned order = 0; order < 2; ++order) {
        CGDataProviderRef provider = CGDataProviderCreateWithData(NULL, rgba, sizeof(rgba), NULL);
        CGImageRef image = CGImageCreate(2, 1, 8, 32, 8, space,
            kCGImageAlphaPremultipliedLast | (order ? kCGBitmapByteOrder32Big : 0),
            provider, NULL, false, kCGRenderingIntentDefault);
        assert(image);
        CGDataProviderRelease(provider);

        unsigned char rendered[sizeof(rgba)] = { 0 };
        CGContextRef context = CGBitmapContextCreate(rendered, 2, 1, 8, 8, space,
            kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
        assert(context);
        CGContextSetBlendMode(context, kCGBlendModeCopy);
        CGContextDrawImage(context, CGRectMake(0, 0, 2, 1), image);
        assert(memcmp(rendered, rgba, sizeof(rgba)) == 0);

        CFDataRef copied = CGDataProviderCopyData(CGImageGetDataProvider(image));
        assert(copied && CFDataGetLength(copied) == sizeof(rgba));
        assert(memcmp(CFDataGetBytePtr(copied), rgba, sizeof(rgba)) == 0);
        CFRelease(copied);
        CGContextRelease(context);
        CGImageRelease(image);
    }
    CGColorSpaceRelease(space);

    puts("COLORED CGIMAGE PASS RGBA premultipliedLast default+32Big provider+render");
    return 0;
}
