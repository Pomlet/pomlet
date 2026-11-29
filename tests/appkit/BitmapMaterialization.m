#import <AppKit/AppKit.h>
#import <CoreGraphics/CoreGraphics.h>
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static void expectPixel(CGImageRef image, const unsigned char expected[4])
{
    unsigned char pixel[4] = {0};
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixel, 1, 1, 8, 4, space,
        kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    assert(context != NULL);
    CGContextSetBlendMode(context, kCGBlendModeCopy);
    CGContextDrawImage(context, CGRectMake(0, 0, 1, 1), image);
    for (unsigned i = 0; i < 4; ++i)
        assert(abs((int)pixel[i] - expected[i]) <= 1);
    CGContextRelease(context);
    CGColorSpaceRelease(space);
}

int main(void)
{
    @autoreleasepool {
        const CGBitmapInfo formats[] = {
            kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big,
            kCGImageAlphaPremultipliedLast,
            kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Big,
            kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little
        };
        const unsigned char sourceBytes[][4] = {
            {64, 32, 16, 128}, {64, 32, 16, 128},
            {128, 64, 32, 16}, {16, 32, 64, 128}
        };
        const unsigned char original[] = {64, 32, 16, 128};
        const unsigned char changed[] = {20, 24, 28, 128};
        const unsigned char changedBytes[][4] = {
            {20, 24, 28, 128}, {20, 24, 28, 128},
            {128, 20, 24, 28}, {28, 24, 20, 128}
        };
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        for (unsigned i = 0; i < 4; ++i) {
            CGDataProviderRef provider = CGDataProviderCreateWithData(NULL, sourceBytes[i], 4, NULL);
            CGImageRef image = CGImageCreate(1, 1, 8, 32, 4, space, formats[i],
                provider, NULL, false, kCGRenderingIntentDefault);
            assert(image != NULL);
            NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithCGImage:image];
            expectPixel(rep.CGImage, original);
            unsigned char *pixels = rep.bitmapData;
            // The planes use the layout bitmapFormat reports: the source's 32-bit little-endian order, or component
            // order with alpha first when the source had it.
            BOOL little = (rep.bitmapFormat & NSBitmapFormatThirtyTwoBitLittleEndian) != 0;
            const unsigned char *planeSource = i == 3 && !little ? sourceBytes[2] : sourceBytes[i];
            const unsigned char *planeChanged = i == 3 && !little ? changedBytes[2] : changedBytes[i];
            assert(memcmp(pixels, planeSource, 4) == 0);
            memcpy(pixels, planeChanged, 4);
            expectPixel(rep.CGImage, changed);
            expectPixel(image, original);

            // A caller may keep the pointer and edit it after an export.
            memcpy(pixels, planeSource, 4);
            expectPixel(rep.CGImage, original);
            [rep release];
            CGImageRelease(image);
            CGDataProviderRelease(provider);
        }
        CGColorSpaceRelease(space);
        puts("BITMAP MATERIALIZATION PASS byte order, edits, retained pointers and original snapshots");
    }
    return 0;
}
