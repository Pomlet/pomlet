#import <CoreGraphics/CoreGraphics.h>
#include <assert.h>
#include <stdio.h>
#include <sys/resource.h>
#include <stdlib.h>
static double cpu(void) { struct rusage r; getrusage(RUSAGE_SELF,&r); return r.ru_utime.tv_sec+r.ru_utime.tv_usec/1e6+r.ru_stime.tv_sec+r.ru_stime.tv_usec/1e6; }
int main(void) {
 unsigned char *pixels=calloc(400*300,4), tile[4*4*4];
 for(int i=0;i<16;i++) { tile[i*4]=tile[i*4+1]=tile[i*4+2]=255;tile[i*4+3]=240+i; }
 CGColorSpaceRef rgb=CGColorSpaceCreateDeviceRGB();
 CGDataProviderRef data=CGDataProviderCreateWithData(NULL,tile,sizeof(tile),NULL);
 CGImageRef mask=CGImageCreate(4,4,8,32,16,rgb,kCGImageAlphaLast,data,NULL,false,kCGRenderingIntentDefault);
 CGContextRef c=CGBitmapContextCreate(pixels,400,300,8,1600,rgb,kCGImageAlphaPremultipliedLast);
 assert(c && mask);CGContextSetInterpolationQuality(c,kCGInterpolationNone);
 double start=cpu();
 for(int pass=0;pass<4;pass++) {
  for(int depth=0;depth<8;depth++) { CGContextSaveGState(c); CGContextClipToMask(c,CGRectMake(0,0,400,300),mask); }
  for(int depth=0;depth<8;depth++) { CGContextSetRGBFillColor(c,1,depth/8.0,0,1);CGContextFillRect(c,CGRectMake(depth,depth,400-depth*2,300-depth*2));CGContextRestoreGState(c); }
 }
 unsigned long long hash=1469598103934665603ULL;for(int i=0;i<400*300*4;i++) hash=(hash^pixels[i])*1099511628211ULL;
 printf("NESTED CLIP cpu=%.6f hash=%llu\n",cpu()-start,hash);
 CGContextRelease(c);CGImageRelease(mask);CGDataProviderRelease(data);CGColorSpaceRelease(rgb);free(pixels);
}
