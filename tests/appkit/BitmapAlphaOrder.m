#import <AppKit/AppKit.h>
#import <CoreGraphics/CoreGraphics.h>
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static void expectPixel(CGImageRef image, const unsigned char expected[4])
{
    assert(image != NULL);
    unsigned char pixel[4] = {0};
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixel, 1, 1, 8, 4, space,
        kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(space);
    assert(context != NULL);
    CGContextSetBlendMode(context, kCGBlendModeCopy);
    CGContextDrawImage(context, CGRectMake(0, 0, 1, 1), image);
    for (unsigned i = 0; i < 4; ++i) {
        if (abs((int)pixel[i] - expected[i]) > 1) {
            fprintf(stderr, "ALPHA ORDER FAIL channel %u got %u expected %u\n", i, pixel[i], expected[i]);
            exit(41);
        }
    }
    CGContextRelease(context);
}

int main(void)
{
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    const CGBitmapInfo orders[] = {kCGBitmapByteOrderDefault,
                                   kCGBitmapByteOrder32Big, kCGBitmapByteOrder32Little};
    const unsigned char rgba[] = {64, 32, 16, 128};
    const unsigned char argb[] = {128, 64, 32, 16};
    const unsigned char bgra[] = {16, 32, 64, 128};
    for (unsigned i = 0; i < 3; ++i) {
        const unsigned char *source = i == 2 ? bgra : argb;
        CGDataProviderRef provider = CGDataProviderCreateWithData(NULL, source, 4, NULL);
        CGImageRef image = CGImageCreate(1, 1, 8, 32, 4, space,
            kCGImageAlphaPremultipliedFirst | orders[i], provider, NULL, false, kCGRenderingIntentDefault);
        CGDataProviderRelease(provider);
        expectPixel(image, rgba);
        CGImageRelease(image);

        unsigned char bytes[4] = {0};
        CGContextRef context = CGBitmapContextCreate(bytes, 1, 1, 8, 4, space,
            kCGImageAlphaPremultipliedFirst | orders[i]);
        assert(context != NULL);
        CGContextSetBlendMode(context, kCGBlendModeCopy);
        CGContextSetRGBFillColor(context, .5, .25, .125, .5);
        CGContextFillRect(context, CGRectMake(0, 0, 1, 1));
        for (unsigned component = 0; component < 4; ++component)
            assert(abs((int)bytes[component] - source[component]) <= 1);
        image = CGBitmapContextCreateImage(context);
        expectPixel(image, rgba);
        CGImageRelease(image);
        CGContextRelease(context);
    }

    unsigned char bytes[4];
    memcpy(bytes, argb, sizeof(bytes));
    unsigned char *planes[] = {bytes};
    NSBitmapImageRep *representation = [[NSBitmapImageRep alloc]
        initWithBitmapDataPlanes:planes pixelsWide:1 pixelsHigh:1 bitsPerSample:8
        samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace
        bitmapFormat:NSBitmapFormatAlphaFirst bytesPerRow:4 bitsPerPixel:32];
    expectPixel(representation.CGImage, rgba);
    NSImage *patternImage = [[NSImage alloc] initWithSize:NSMakeSize(1, 1)];
    [patternImage addRepresentation:representation];
    unsigned char tiled[4 * 4 * 4] = {0};
    CGContextRef context = CGBitmapContextCreate(tiled, 4, 4, 8, 16, space,
        kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    assert(context != NULL);
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:[NSGraphicsContext graphicsContextWithCGContext:context flipped:NO]];
    [[NSColor colorWithPatternImage:patternImage] setFill];
    CGContextFillRect(context, CGRectMake(0, 0, 4, 4));
    [NSGraphicsContext restoreGraphicsState];
    for (unsigned pixel = 0; pixel < 16; ++pixel)
        for (unsigned channel = 0; channel < 4; ++channel)
            assert(abs((int)tiled[pixel * 4 + channel] - rgba[channel]) <= 1);
    CGContextRelease(context);
    [patternImage release];
    [representation release];
    CGColorSpaceRelease(space);
    [pool drain];
    puts("BITMAP ALPHA ORDER PASS default and explicit ARGB/BGRA reads writes snapshots and AppKit planes");
    return 0;
}
