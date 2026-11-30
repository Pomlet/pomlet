// a transparency layer composites what was drawn into it with the context's alpha and clip, and
// leaves every other pixel alone in the normal blend mode; the copy blend mode still replaces the whole clip area.
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define SIDE 32
static unsigned checks;
static void check(BOOL value, const char *name) {
    if (!value) {
        fprintf(stderr, "FAIL %s\n", name);
        exit(1);
    }
    ++checks;
}

static unsigned char pixels[SIDE * SIDE * 4];

// RGBA at (x, y) from the bottom left, as 0xRRGGBBAA.
static unsigned pixel(int x, int y) {
    unsigned char *p = pixels + ((SIDE - 1 - y) * SIDE + x) * 4;
    return (unsigned) p[0] << 24 | p[1] << 16 | p[2] << 8 | p[3];
}

static BOOL near(unsigned value, unsigned expected) {
    for (int shift = 0; shift < 32; shift += 8) {
        int a = (value >> shift) & 0xff, b = (expected >> shift) & 0xff;
        if (abs(a - b) > 2)
            return NO;
    }
    return YES;
}

static CGContextRef redContext(void) {
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixels, SIDE, SIDE, 8, SIDE * 4, space,
            kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(space);
    CGContextSetRGBFillColor(context, 1, 0, 0, 1);
    CGContextFillRect(context, CGRectMake(0, 0, SIDE, SIDE));
    return context;
}

int main(void) {
    @autoreleasepool {
        CGContextRef context = redContext();
        CGContextSetAlpha(context, 0.5);
        CGContextBeginTransparencyLayer(context, NULL);
        CGContextSetRGBFillColor(context, 0, 0, 1, 1);
        CGContextFillRect(context, CGRectMake(8, 8, 8, 8));
        CGContextFillRect(context, CGRectMake(9, 9, 2, 2));
        CGContextEndTransparencyLayer(context);
        check(near(pixel(10, 10), 0x800080ff), "layer blended with alpha once");
        check(pixel(20, 20) == 0xff0000ff && pixel(7, 7) == 0xff0000ff, "outside the drawing unchanged");
        CGContextRelease(context);

        context = redContext();
        CGContextBeginTransparencyLayer(context, NULL);
        CGContextEndTransparencyLayer(context);
        check(pixel(0, 0) == 0xff0000ff && pixel(31, 31) == 0xff0000ff, "empty layer changes nothing");
        CGContextRelease(context);

        context = redContext();
        CGContextClipToRect(context, CGRectMake(0, 0, 12, SIDE));
        CGContextBeginTransparencyLayer(context, NULL);
        CGContextSetRGBFillColor(context, 0, 1, 0, 1);
        CGContextFillRect(context, CGRectMake(8, 8, 8, 8));
        CGContextBeginTransparencyLayer(context, NULL);
        CGContextSetRGBFillColor(context, 0, 0, 1, 1);
        CGContextFillRect(context, CGRectMake(2, 2, 2, 2));
        CGContextEndTransparencyLayer(context);
        CGContextEndTransparencyLayer(context);
        check(pixel(10, 10) == 0x00ff00ff, "clip applies when compositing");
        check(pixel(14, 10) == 0xff0000ff, "clipped part unchanged");
        check(pixel(3, 3) == 0x0000ffff, "nested layer drawn");
        CGContextRelease(context);

        context = redContext();
        CGContextSetBlendMode(context, kCGBlendModeCopy);
        CGContextBeginTransparencyLayer(context, NULL);
        CGContextSetRGBFillColor(context, 0, 0, 1, 1);
        CGContextFillRect(context, CGRectMake(8, 8, 8, 8));
        CGContextEndTransparencyLayer(context);
        check(pixel(10, 10) == 0x0000ffff, "copied layer drawn");
        check(pixel(20, 20) == 0, "copy replaces outside the drawing");
        CGContextRelease(context);
    }
    printf("PASS TransparencyLayerDamage (%u checks)\n", checks);
    return 0;
}
