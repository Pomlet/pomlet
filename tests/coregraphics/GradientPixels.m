#include <CoreGraphics/CoreGraphics.h>
#include <CoreFoundation/CoreFoundation.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>

static unsigned char pixels[256 * 4 * 4];
static CGContextRef makeContext(CGColorSpaceRef space) {
    memset(pixels, 0, sizeof(pixels));
    return CGBitmapContextCreate(pixels, 256, 4, 8, 256 * 4, space, kCGImageAlphaPremultipliedLast);
}
static unsigned char *pixel(size_t x) { return pixels + 256 * 4 + x * 4; }
static void closeByte(unsigned actual, unsigned expected) { assert(abs((int)actual - (int)expected) <= 8); }
int main(void) {
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CGFloat components[] = {1, 0, 0, 1, 0, 0, 1, 1};
    CGFloat stops[] = {0, 1};
    CGGradientRef gradient = CGGradientCreateWithColorComponents(rgb, components, stops, 2);
    assert(gradient != NULL);
    memset(components, 0, sizeof(components));
    stops[0] = stops[1] = 0.5;
    CGGradientRef retained = CGGradientRetain(gradient);
    CGGradientRelease(gradient);
    CGContextRef context = makeContext(rgb);
    CGContextDrawLinearGradient(context, retained, CGPointMake(32, 0), CGPointMake(224, 0), 0);
    assert(pixel(10)[3] == 0 && pixel(240)[3] == 0);
    closeByte(pixel(80)[0], 191); closeByte(pixel(80)[2], 64); assert(pixel(80)[3] == 255);
    closeByte(pixel(128)[0], 127); closeByte(pixel(128)[2], 128);
    closeByte(pixel(176)[0], 63); closeByte(pixel(176)[2], 192);
    CGContextRelease(context);

    context = makeContext(rgb);
    CGContextDrawLinearGradient(context, retained, CGPointMake(32, 0), CGPointMake(224, 0), kCGGradientDrawsBeforeStartLocation | kCGGradientDrawsAfterEndLocation);
    assert(pixel(10)[0] == 255 && pixel(10)[2] == 0 && pixel(240)[0] == 0 && pixel(240)[2] == 255);
    CGContextRelease(context);

    context = makeContext(rgb);
    CGContextClipToRect(context, CGRectMake(80, 0, 80, 4));
    CGContextTranslateCTM(context, 32, 0);
    CGContextScaleCTM(context, 2, 1);
    CGContextDrawLinearGradient(context, retained, CGPointMake(0, 0), CGPointMake(96, 0), kCGGradientDrawsBeforeStartLocation | kCGGradientDrawsAfterEndLocation);
    assert(pixel(40)[3] == 0 && pixel(180)[3] == 0);
    closeByte(pixel(128)[0], 127); closeByte(pixel(128)[2], 128); assert(pixel(128)[3] == 255);
    CGContextRelease(context);
    CGGradientRelease(retained);

    CGFloat alphaComponents[] = {1,0,0,0,0,0,1,1};
    gradient = CGGradientCreateWithColorComponents(rgb, alphaComponents, NULL, 2);
    context = makeContext(rgb);
    CGContextDrawLinearGradient(context, gradient, CGPointMake(0, 0), CGPointMake(256, 0), 0);
    closeByte(pixel(128)[0],64); closeByte(pixel(128)[2],64); closeByte(pixel(128)[3],128);
    CGContextRelease(context); CGGradientRelease(gradient);

    CGColorRef red = CGColorCreateGenericRGB(1,0,0,1);
    CGColorRef blue = CGColorCreateGenericRGB(0,0,1,1);
    const void *colors[] = {red,blue};
    CFArrayRef array = CFArrayCreate(NULL, colors, 2, &kCFTypeArrayCallBacks);
    gradient = CGGradientCreateWithColors(rgb,array,NULL);
    CFRelease(array); CGColorRelease(red); CGColorRelease(blue);
    assert(gradient != NULL);
    context = makeContext(rgb);
    CGContextDrawLinearGradient(context,gradient,CGPointMake(0,0),CGPointMake(256,0),0);
    closeByte(pixel(64)[0],191); closeByte(pixel(64)[2],64);
    CGContextRelease(context); CGGradientRelease(gradient);

    CGColorRef white = CGColorCreateGenericGray(1,1);
    CGColorRef black = CGColorCreateGenericGray(0,1);
    const void *grayColors[] = {white,black};
    array = CFArrayCreate(NULL,grayColors,2,&kCFTypeArrayCallBacks);
    gradient = CGGradientCreateWithColors(rgb,array,NULL);
    CFRelease(array); CGColorRelease(white); CGColorRelease(black);
    assert(gradient != NULL);
    context = makeContext(rgb);
    CGContextDrawLinearGradient(context,gradient,CGPointMake(0,0),CGPointMake(256,0),0);
    closeByte(pixel(128)[0],127); closeByte(pixel(128)[1],127); closeByte(pixel(128)[2],127);
    CGContextRelease(context); CGGradientRelease(gradient);
    CGColorSpaceRelease(rgb);
    puts("COREGRAPHICS GRADIENT PIXELS PASS");
    return 0;
}
