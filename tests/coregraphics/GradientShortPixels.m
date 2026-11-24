#include <CoreGraphics/CoreGraphics.h>
#include <assert.h>
#include <stdlib.h>
#include <stdio.h>
#include <string.h>
#include <math.h>

static unsigned char pixels[12*4];
static void render(CGColorSpaceRef rgb, const CGFloat *components, const CGFloat *locations, size_t count) {
    memset(pixels,0,sizeof(pixels));
    CGContextRef context = CGBitmapContextCreate(pixels,12,1,8,48,rgb,kCGImageAlphaPremultipliedLast);
    CGGradientRef gradient = CGGradientCreateWithColorComponents(rgb,components,locations,count);
    assert(context != NULL && gradient != NULL);
    CGContextDrawLinearGradient(context,gradient,CGPointMake(2,0),CGPointMake(8,0),0);
    CGContextRelease(context); CGGradientRelease(gradient);
}
static void reference(const unsigned char *expected) {
    for (size_t x=0;x<12;x++) {
        unsigned actualAlpha=pixels[x*4+3], expectedAlpha=expected[x*4+3];
        assert(abs((int)actualAlpha-(int)expectedAlpha)<=9);
        for (size_t j=0;j<3;j++) {
            if(actualAlpha==0 || expectedAlpha==0) {
                assert(pixels[x*4+j]==0 && expected[x*4+j]==0);
            } else {
                double actualColor=255.0*pixels[x*4+j]/actualAlpha;
                double expectedColor=255.0*expected[x*4+j]/expectedAlpha;
                assert(fabs(actualColor-expectedColor)<=9);
            }
        }
    }
}

int main(void) {
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    const CGFloat locations[] = {0,1};
    const CGFloat components[] = {1,0,0,1,0,0,1,1};
    render(rgb,components,locations,2);
    // Native x86_64 macOS26.2 reference. Compare straight colors and alpha
    // separately because Quartz quantizes short ramps before premultiplication.
    const unsigned char expected[] = {0,0,0,0,0,0,0,0,228,0,28,255,191,0,64,255,154,0,100,255,100,0,155,255,64,0,191,255,28,0,228,255,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0};
    reference(expected);
    const CGFloat alpha[] = {1,0,0,0,0,0,1,1};
    render(rgb,alpha,locations,2);
    const unsigned char expectedAlpha[] = {0,0,0,0,0,0,0,0,25,0,3,28,48,0,16,64,60,0,39,100,61,0,94,155,48,0,143,191,25,0,204,228,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0};
    reference(expectedAlpha);
    const CGFloat hardLocations[] = {0,0.5,0.5,1};
    const CGFloat hardComponents[] = {1,0,0,1,1,0,0,1,0,0,1,1,0,0,1,1};
    render(rgb,hardComponents,hardLocations,4);
    assert(pixels[4*4]==255 && pixels[4*4+2]==0 && pixels[5*4]==0 && pixels[5*4+2]==255);
    CGColorSpaceRelease(rgb);
    puts("COREGRAPHICS SHORT GRADIENT PIXELS PASS");
}
