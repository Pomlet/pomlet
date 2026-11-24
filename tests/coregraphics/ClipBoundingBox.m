#import <CoreGraphics/CoreGraphics.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

static void expectBounds(CGContextRef context, const char *label, CGRect expected) {
    CGRect actual = CGContextGetClipBoundingBox(context);
    if (!isfinite(actual.origin.x) || !isfinite(actual.origin.y) ||
        !isfinite(actual.size.width) || !isfinite(actual.size.height) ||
        fabs(actual.origin.x - expected.origin.x) > 0.000001 ||
        fabs(actual.origin.y - expected.origin.y) > 0.000001 ||
        fabs(actual.size.width - expected.size.width) > 0.000001 ||
        fabs(actual.size.height - expected.size.height) > 0.000001) {
        fprintf(stderr, "%s: actual=(%g,%g,%g,%g), expected=(%g,%g,%g,%g)\n",
                label, actual.origin.x, actual.origin.y,
                actual.size.width, actual.size.height,
                expected.origin.x, expected.origin.y,
                expected.size.width, expected.size.height);
        exit(1);
    }
    printf("ClipBoundingBox %s PASS (%g,%g,%g,%g)\n", label,
           actual.origin.x, actual.origin.y, actual.size.width, actual.size.height);
}

static CGImageRef opaqueMask(void) {
    static const unsigned char pixels[] = {255, 255, 255, 255};
    CGColorSpaceRef gray = CGColorSpaceCreateDeviceGray();
    CGDataProviderRef provider = CGDataProviderCreateWithData(NULL, pixels, sizeof(pixels), NULL);
    CGImageRef image = CGImageCreate(2, 2, 8, 8, 2, gray, kCGImageAlphaNone,
                                    provider, NULL, false, kCGRenderingIntentDefault);
    CGDataProviderRelease(provider);
    CGColorSpaceRelease(gray);
    if (image == NULL) {
        fputs("ClipBoundingBox mask construction failed\n", stderr);
        exit(1);
    }
    return image;
}

int main(void) {
    unsigned char pixels[32 * 32 * 4] = {0};
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixels, 32, 32, 8, 32 * 4, rgb,
                                                kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(rgb);
    if (context == NULL) {
        fputs("ClipBoundingBox bitmap context construction failed\n", stderr);
        return 1;
    }
    CGImageRef mask = opaqueMask();

    expectBounds(context, "initial surface", CGRectMake(0, 0, 32, 32));
    CGContextSaveGState(context);
    CGContextClipToRect(context, CGRectMake(4, 5, 8, 9));
    expectBounds(context, "rectangle", CGRectMake(4, 5, 8, 9));

    CGContextTranslateCTM(context, 2, 3);
    expectBounds(context, "translated current space", CGRectMake(2, 2, 8, 9));
    CGContextScaleCTM(context, 2, 3);
    expectBounds(context, "scaled current space", CGRectMake(1, 2.0 / 3, 4, 3));

    CGContextSaveGState(context);
    CGContextClipToRect(context, CGRectMake(2, 1, 2, 2));
    expectBounds(context, "nested intersection", CGRectMake(2, 1, 2, 2));
    CGContextRestoreGState(context);
    expectBounds(context, "restored clip and transform", CGRectMake(1, 2.0 / 3, 4, 3));

    CGContextSaveGState(context);
    CGContextSetInterpolationQuality(context, kCGInterpolationNone);
    CGContextClipToMask(context, CGRectMake(0, 1, 3, 1), mask);
    expectBounds(context, "mask intersection", CGRectMake(1, 1, 2, 1));
    CGContextTranslateCTM(context, -1, 2);
    expectBounds(context, "mask retains creation transform", CGRectMake(2, -1, 2, 1));
    CGContextRestoreGState(context);
    expectBounds(context, "mask restore", CGRectMake(1, 2.0 / 3, 4, 3));
    CGContextRestoreGState(context);
    expectBounds(context, "original surface restored", CGRectMake(0, 0, 32, 32));

    CGContextSaveGState(context);
    CGContextClipToRect(context, CGRectMake(-4, 28, 12, 12));
    expectBounds(context, "surface intersection", CGRectMake(0, 28, 8, 4));
    CGContextRestoreGState(context);

    CGContextSaveGState(context);
    CGContextBeginPath(context);
    CGContextAddRect(context, CGRectMake(3, 6, 11, 12));
    CGContextEOClip(context);
    expectBounds(context, "even-odd path", CGRectMake(3, 6, 11, 12));
    CGContextClipToRect(context, CGRectMake(28, 28, 2, 2));
    if (!CGRectIsEmpty(CGContextGetClipBoundingBox(context))) {
        fputs("ClipBoundingBox disjoint intersection is not empty\n", stderr);
        return 1;
    }
    CGContextRestoreGState(context);
    expectBounds(context, "empty intersection restore", CGRectMake(0, 0, 32, 32));

    CGImageRelease(mask);
    CGContextRelease(context);
    fputs("ClipBoundingBox initial rectangle CTM nested mask path empty restore ALL PASS\n", stderr);
    return 0;
}
