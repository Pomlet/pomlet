#include <CoreGraphics/CoreGraphics.h>
#include <assert.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

int main(void) {
    unsigned char pixels[256 * 4 * 4] = {0};
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixels, 256, 4, 8, 256 * 4, rgb, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    const CGFloat components[] = {1, 0, 0, 1, 0, 0, 1, 1};
    CGGradientRef gradient = CGGradientCreateWithColorComponents(rgb, components, NULL, 2);
    assert(context != NULL && gradient != NULL);

    CGContextTranslateCTM(context, 256, 0);
    CGContextRotateCTM(context, M_PI / 2);
    CGContextDrawLinearGradient(context, gradient, CGPointMake(0, 0), CGPointMake(0, 256), 0);
    const unsigned char *left = pixels + 256 * 4 + 64 * 4;
    const unsigned char *right = pixels + 256 * 4 + 192 * 4;
    // A rotated vertical axis becomes a horizontal blue-to-red ramp.
    assert(abs((int)left[0] - 64) <= 8 && abs((int)left[2] - 191) <= 8);
    assert(abs((int)right[0] - 192) <= 8 && abs((int)right[2] - 63) <= 8);
    assert(left[1] == 0 && right[1] == 0 && left[3] == 255 && right[3] == 255);

    CGContextRelease(context);
    CGGradientRelease(gradient);
    CGColorSpaceRelease(rgb);
    puts("COREGRAPHICS GRADIENT ROTATION PASS");
    return 0;
}
