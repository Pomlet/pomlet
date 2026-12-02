// Consecutive transparency layers of one context each start transparent: what an earlier layer drew, including
// antialiased edges and images, does not show through a later layer covering the whole context.
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#include <stdio.h>
#include <stdlib.h>

#define SIDE 32

static CGContextRef drawnContext(unsigned char *pixels, CGImageRef image) {
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixels, SIDE, SIDE, 8, SIDE * 4, space,
            kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(space);
    CGContextSetRGBFillColor(context, 1, 0, 0, 1);
    CGContextFillRect(context, CGRectMake(0, 0, SIDE, SIDE));

    CGContextSetAlpha(context, 0.5);
    CGContextBeginTransparencyLayer(context, NULL);
    CGContextSetRGBFillColor(context, 0, 0, 1, 1);
    CGContextFillEllipseInRect(context, CGRectMake(2.3, 2.3, 9.4, 9.4));
    CGContextDrawImage(context, CGRectMake(20, 2, 4, 4), image);
    CGContextEndTransparencyLayer(context);
    return context;
}

int main(void) {
    @autoreleasepool {
        static unsigned char white[4 * 4 * 4], layered[SIDE * SIDE * 4], direct[SIDE * SIDE * 4];
        for (int i = 0; i < (int) sizeof white; i++)
            white[i] = 0xff;
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        CGContextRef imageContext = CGBitmapContextCreate(white, 4, 4, 8, 16, space,
                kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
        CGImageRef image = CGBitmapContextCreateImage(imageContext);

        CGContextRef context = drawnContext(layered, image);
        for (int i = 0; i < 2; i++) {
            CGContextBeginTransparencyLayer(context, NULL);
            CGContextSetRGBFillColor(context, 0, 1, 0, 0.25);
            CGContextFillRect(context, CGRectMake(0, 0, SIDE, SIDE));
            CGContextEndTransparencyLayer(context);
        }

        context = drawnContext(direct, image);
        for (int i = 0; i < 2; i++) {
            CGContextSetRGBFillColor(context, 0, 1, 0, 0.25);
            CGContextFillRect(context, CGRectMake(0, 0, SIDE, SIDE));
        }

        for (int i = 0; i < SIDE * SIDE * 4; i++)
            if (abs(layered[i] - direct[i]) > 3) {
                fprintf(stderr, "FAIL pixel %d channel %d: %d, want %d\n", i / 4, i % 4, layered[i], direct[i]);
                return 1;
            }
        printf("PASS\n");
    }
    return 0;
}
