#import <Foundation/Foundation.h>
#import <ImageIO/ImageIO.h>
#import <CoreGraphics/CoreGraphics.h>
#include <assert.h>
#include <stdio.h>

static CGImageRef imageForPage(unsigned page) {
    size_t size=8u<<page;
    CGColorSpaceRef space=CGColorSpaceCreateDeviceRGB();
    CGContextRef context=CGBitmapContextCreate(NULL,size,size,8,size*4,space,
            (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    assert(context);
    CGContextSetRGBFillColor(context,page==0,page==1,page==2,1);
    CGContextFillRect(context,CGRectMake(0,0,size,size));
    CGImageRef image=CGBitmapContextCreateImage(context);
    CGContextRelease(context);
    CGColorSpaceRelease(space);
    return image;
}
int main(void) {
    @autoreleasepool {
        for (unsigned count=1;count<=3;count++) {
            NSMutableData *data=[NSMutableData data];
            CGImageDestinationRef dest=CGImageDestinationCreateWithData((CFMutableDataRef)data,CFSTR("public.tiff"),count,NULL);
            assert(dest);
            for (unsigned page=0;page<count;page++) {
                CGImageRef image=imageForPage(page);
                CGImageDestinationAddImage(dest,image,NULL);
                CGImageRelease(image);
            }
            assert(CGImageDestinationFinalize(dest));
            CFRelease(dest);
            CGImageSourceRef source=CGImageSourceCreateWithData((CFDataRef)data,NULL);
            assert(source);
            size_t decoded=CGImageSourceGetCount(source);
            printf("TIFF requested=%u decoded=%zu bytes=%lu\n",count,decoded,(unsigned long)data.length);
            fflush(stdout);
            assert(decoded==count);
            for (unsigned page=0;page<count;page++) {
                CGImageRef image=CGImageSourceCreateImageAtIndex(source,page,NULL);
                size_t size=8u<<page;
                assert(image && CGImageGetWidth(image)==size && CGImageGetHeight(image)==size);
                unsigned char pixel[4]={0};
                CGColorSpaceRef space=CGColorSpaceCreateDeviceRGB();
                CGContextRef context=CGBitmapContextCreate(pixel,1,1,8,4,space,(CGBitmapInfo)kCGImageAlphaPremultipliedLast);
                CGContextDrawImage(context,CGRectMake(0,0,1,1),image);
                printf("PIXEL %u %u %u %u %u\n",page,pixel[0],pixel[1],pixel[2],pixel[3]);fflush(stdout);
                // Permit the rasterizer's existing one-byte opaque-channel rounding.
                assert((page==0?pixel[0]>=254:pixel[0]==0) && (page==1?pixel[1]>=254:pixel[1]==0) && (page==2?pixel[2]>=254:pixel[2]==0) && pixel[3]>=254);
                CGContextRelease(context);CGColorSpaceRelease(space);CGImageRelease(image);
            }
            CFRelease(source);
        }
        puts("PASS single and multipage TIFF directories, dimensions and decoded colors");
    }
}
