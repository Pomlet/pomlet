// A layer that masks to its bounds clips its sublayers exactly at a square edge, and rounds the
// clip only with a corner radius. The layer sits in the middle of the bitmap, so either row order gives the same pixels.
#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#import <CoreGraphics/CoreGraphics.h>
#include <stdio.h>
#include <stdlib.h>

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

static unsigned alphaAt(int x, int y) {
    return pixels[(y * SIDE + x) * 4 + 3];
}

static void render(CGFloat radius) {
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGFloat green[] = {0, 1, 0, 1};
    CGColorRef color = CGColorCreate(space, green);
    CALayer *clip = [CALayer layer];
    clip.anchorPoint = CGPointZero;
    clip.frame = CGRectMake(4, 4, 24, 24);
    clip.masksToBounds = YES;
    clip.cornerRadius = radius;
    CALayer *fill = [CALayer layer];
    fill.anchorPoint = CGPointZero;
    fill.frame = CGRectMake(-10, -10, 60, 60);
    fill.backgroundColor = color;
    [clip addSublayer:fill];
    CALayer *root = [CALayer layer];
    root.anchorPoint = CGPointZero;
    root.frame = CGRectMake(0, 0, SIDE, SIDE);
    [root addSublayer:clip];

    memset(pixels, 0, sizeof(pixels));
    CGContextRef context = CGBitmapContextCreate(pixels, SIDE, SIDE, 8, SIDE * 4, space,
            kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    [root renderInContext:context];
    CGContextRelease(context);
    CGColorRelease(color);
    CGColorSpaceRelease(space);
}

int main(void) {
    @autoreleasepool {
        render(0);
        check(alphaAt(16, 16) == 255 && pixels[(16 * SIDE + 16) * 4 + 1] == 255, "inside is drawn");
        check(alphaAt(4, 4) == 255 && alphaAt(27, 27) == 255 && alphaAt(4, 27) == 255, "square corners are drawn");
        check(alphaAt(3, 16) == 0 && alphaAt(28, 16) == 0 && alphaAt(16, 3) == 0 && alphaAt(16, 28) == 0,
              "outside is clipped");

        render(8);
        check(alphaAt(16, 16) == 255, "inside a rounded clip is drawn");
        check(alphaAt(4, 4) == 0 && alphaAt(27, 27) == 0, "rounded corners are clipped");
        check(alphaAt(3, 16) == 0, "outside a rounded clip is clipped");
    }
    printf("PASS MasksToBoundsClip (%u checks)\n", checks);
    return 0;
}
