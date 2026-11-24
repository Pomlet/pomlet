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
static void analytical(BOOL transparent) {
    for (size_t x=0;x<12;x++) {
        double t=((double)x+0.5-2)/6;
        double alpha=transparent ? t : 1;
        int expected[4]={0,0,0,0};
        if(t>=0 && t<=1) {
            expected[0]=(int)lround(255*(1-t)*alpha);
            expected[2]=(int)lround(255*t*alpha);
            expected[3]=(int)lround(255*alpha);
        }
        for(size_t j=0;j<4;j++) assert(abs((int)pixels[x*4+j]-expected[j])<=1);
    }
}

int main(void) {
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    const CGFloat locations[] = {0,1};
    const CGFloat components[] = {1,0,0,1,0,0,1,1};
    render(rgb,components,locations,2);
    analytical(NO);
    const CGFloat alpha[] = {1,0,0,0,0,0,1,1};
    render(rgb,alpha,locations,2);
    analytical(YES);
    const CGFloat hardLocations[] = {0,0.5,0.5,1};
    const CGFloat hardComponents[] = {1,0,0,1,1,0,0,1,0,0,1,1,0,0,1,1};
    render(rgb,hardComponents,hardLocations,4);
    assert(pixels[4*4]==255 && pixels[4*4+2]==0 && pixels[5*4]==0 && pixels[5*4+2]==255);
    CGColorSpaceRelease(rgb);
    puts("COREGRAPHICS ANALYTICAL GRADIENT PIXELS PASS");
}
