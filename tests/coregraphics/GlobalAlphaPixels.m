#include <CoreGraphics/CoreGraphics.h>
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
static unsigned char pixels[8*4*4];
static CGContextRef makeContext(CGColorSpaceRef space) {
    memset(pixels,0,sizeof(pixels));
    CGContextRef result=CGBitmapContextCreate(pixels,8,4,8,32,space,kCGImageAlphaPremultipliedLast);
    CGContextSetInterpolationQuality(result,kCGInterpolationNone);
    return result;
}
static void check(unsigned expected) {
    unsigned actual=pixels[32+4*4+3];
    fprintf(stderr,"alpha actual%u expected%u\n",actual,expected);
    assert(abs((int)actual-(int)expected)<=1);
}
int main(void) {
    CGColorSpaceRef rgb=CGColorSpaceCreateDeviceRGB();
    CGContextRef c=makeContext(rgb);
    CGContextSetRGBFillColor(c,1,0,0,0.5);
    CGContextSetAlpha(c,0.5);
    CGContextFillRect(c,CGRectMake(0,0,8,4)); check(64);
    CGContextRelease(c);

    c=makeContext(rgb);
    CGContextSetAlpha(c,0.5);
    CGContextSetRGBFillColor(c,0,0,1,0.25);
    CGContextFillRect(c,CGRectMake(0,0,8,4)); check(32);
    CGContextRelease(c);

    unsigned char source[]={128,0,0,128};
    CGContextRef imageContext=CGBitmapContextCreate(source,1,1,8,4,rgb,kCGImageAlphaPremultipliedLast);
    CGImageRef image=CGBitmapContextCreateImage(imageContext);
    c=makeContext(rgb);
    CGContextSetAlpha(c,0.5);
    CGContextDrawImage(c,CGRectMake(0,0,8,4),image); check(64);
    CGContextRelease(c);

    c=makeContext(rgb);
    CGContextSetAlpha(c,0.5);
    CGContextSetRGBFillColor(c,1,0,0,0.5);
    CGContextBeginTransparencyLayer(c,NULL);
    CGContextFillRect(c,CGRectMake(0,0,8,4));
    CGContextFillRect(c,CGRectMake(0,0,8,4));
    CGContextEndTransparencyLayer(c); check(96);
    CGContextRelease(c);

    c=makeContext(rgb);
    CGContextClipToMask(c,CGRectMake(0,0,8,4),image);
    CGContextSetAlpha(c,0.5);
    CGContextBeginTransparencyLayer(c,NULL);
    CGContextSetRGBFillColor(c,1,0,0,1);
    CGContextFillRect(c,CGRectMake(0,0,8,4));
    CGContextEndTransparencyLayer(c); check(64);
    CGContextRelease(c);
    c=makeContext(rgb);
    CGContextSetAlpha(c,0.5);
    CGContextTranslateCTM(c,2,1);
    CGContextClipToRect(c,CGRectMake(0,0,4,2));
    CGAffineTransform before = CGContextGetCTM(c);
    CGContextBeginTransparencyLayer(c,NULL);
    CGContextSetRGBFillColor(c,1,0,0,1);
    CGContextFillRect(c,CGRectMake(0,0,4,2));
    CGContextEndTransparencyLayer(c); check(128);
    assert(CGAffineTransformEqualToTransform(before,CGContextGetCTM(c)));
    assert(pixels[32+1*4+3]==0 && pixels[32+6*4+3]==0);
    memset(pixels,0,sizeof(pixels));
    CGContextSetRGBFillColor(c,1,0,0,1);
    CGContextFillRect(c,CGRectMake(0,0,8,4)); check(128);
    assert(pixels[32+1*4+3]==0 && pixels[32+6*4+3]==0);
    CGContextRelease(c);
    CGImageRelease(image); CGContextRelease(imageContext); CGColorSpaceRelease(rgb);
    puts("GlobalAlphaPixels PASS");
}
