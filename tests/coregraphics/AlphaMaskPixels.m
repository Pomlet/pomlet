#include <CoreGraphics/CoreGraphics.h>
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
static unsigned char pixels[16 * 4 * 4];
static CGContextRef context(CGColorSpaceRef rgb) {
    memset(pixels, 0, sizeof(pixels));
    CGContextRef result = CGBitmapContextCreate(pixels, 16, 4, 8, 64, rgb, kCGImageAlphaPremultipliedLast);
    CGContextSetInterpolationQuality(result,kCGInterpolationNone);
    return result;
}
static void check(unsigned x, unsigned value) {
    unsigned char *p = pixels + 64 + x * 4;
    fprintf(stderr,"x=%u actual=%u expected=%u\n",x,p[3],value); assert(abs((int)p[3] - (int)value) <= 1);
    assert(abs((int)p[0] - (int)value) <= 1);
}
int main(void) {
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    unsigned char source[] = {255,0,0,0, 255,0,0,64, 255,0,0,128, 255,0,0,255};
    CGDataProviderRef provider = CGDataProviderCreateWithData(NULL, source, sizeof(source), NULL);
    CGImageRef image = CGImageCreate(4,1,8,32,16,rgb,kCGImageAlphaLast,provider,NULL,false,kCGRenderingIntentDefault);
    CGContextRef c = context(rgb);
    CGContextClipToMask(c, CGRectMake(0,0,16,4), image);
    CGContextSetRGBFillColor(c,1,0,0,1);
    CGContextFillRect(c,CGRectMake(0,0,16,4));
    check(1,0); check(5,64); check(9,128); check(13,255);
    CGContextRelease(c);

    c = context(rgb);
    CGContextSaveGState(c);
    CGContextClipToRect(c,CGRectMake(4,0,8,4));
    CGContextTranslateCTM(c,4,0);
    CGContextClipToMask(c,CGRectMake(0,0,8,4),image);
    CGContextClipToMask(c,CGRectMake(0,0,8,4),image);
    CGContextSetRGBFillColor(c,1,0,0,1);
    CGContextFillRect(c,CGRectMake(-4,0,16,4));
    check(1,0); check(5,0); check(7,16); check(9,64); check(11,255); check(13,0);
    CGContextRestoreGState(c);
    CGContextSetRGBFillColor(c,1,0,0,1);
    CGContextFillRect(c,CGRectMake(12,0,4,4));
    check(13,255);
    CGContextRelease(c);

    unsigned char inverse[] = {0,64,128,255};
    CGDataProviderRef grayProvider = CGDataProviderCreateWithData(NULL,inverse,sizeof(inverse),NULL);
    CGImageRef mask = CGImageMaskCreate(4,1,8,8,4,grayProvider,NULL,false);
    c = context(rgb);
    CGContextClipToMask(c,CGRectMake(0,0,16,4),mask);
    CGContextSetRGBFillColor(c,1,0,0,1);
    CGContextFillRect(c,CGRectMake(0,0,16,4));
    check(1,255); check(5,191); check(9,127); check(13,0);
    CGContextRelease(c);
    CGImageRelease(mask); CGDataProviderRelease(grayProvider);
    CGImageRelease(image); CGDataProviderRelease(provider); CGColorSpaceRelease(rgb);
    puts("AlphaMaskPixels PASS");
}
