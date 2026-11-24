#import <Foundation/Foundation.h>
#import <ImageIO/ImageIO.h>
#import <CoreGraphics/CoreGraphics.h>
#include <assert.h>
#include <math.h>
#include <stdio.h>
static const unsigned char imageData[] = {137,80,78,71,13,10,26,10,0,0,0,13,73,72,68,82,0,0,0,8,0,0,0,4,8,6,0,0,0,179,205,126,240,0,0,0,22,73,68,65,84,120,156,99,248,207,192,240,31,25,163,113,255,99,136,80,95,1,0,81,20,63,193,104,48,186,69,0,0,0,0,73,69,78,68,174,66,96,130};
static NSDictionary *thumbnailOptions(id maximum)
{
    return @{ (id)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
        (id)kCGImageSourceThumbnailMaxPixelSize: maximum };
}
int main(void)
{
    @autoreleasepool {
        CFArrayRef types = CGImageSourceCopyTypeIdentifiers();
        assert(types && CFArrayContainsValue(types, CFRangeMake(0, CFArrayGetCount(types)), CFSTR("public.png")));
        CFRelease(types);
        CGImageSourceRef source = CGImageSourceCreateIncremental(NULL);
        assert(source && CGImageSourceGetCount(source) == 0);
        NSData *prefix = [NSData dataWithBytes:imageData length:4];
        CGImageSourceUpdateData(source, (CFDataRef)prefix, false);
        assert(CGImageSourceGetCount(source) == 0);
        assert(CGImageSourceCreateImageAtIndex(source, 0, NULL) == NULL);
        NSData *complete = [NSData dataWithBytes:imageData length:sizeof(imageData)];
        CGImageSourceUpdateData(source, (CFDataRef)complete, true);
        assert(CGImageSourceGetCount(source) == 1);
        assert(CFEqual(CGImageSourceGetType(source), CFSTR("public.png")));
        CGImageRef image = CGImageSourceCreateImageAtIndex(source, 0, NULL);
        assert(image && CGImageGetWidth(image) == 8 && CGImageGetHeight(image) == 4);
        CGImageRelease(image);
        assert(CGImageSourceCreateImageAtIndex(source, 1, NULL) == NULL);
        assert(CGImageSourceCopyPropertiesAtIndex(source, 1, NULL) == NULL);
        assert(CGImageSourceCreateThumbnailAtIndex(source, 1, (CFDictionaryRef)thumbnailOptions(@2)) == NULL);
        CGImageRef thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, (CFDictionaryRef)thumbnailOptions(@2));
        assert(thumbnail && CGImageGetWidth(thumbnail) == 2 && CGImageGetHeight(thumbnail) == 1);
        unsigned char pixels[8] = {0};
        CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
        CGContextRef context = CGBitmapContextCreate(pixels, 2, 1, 8, 8, rgb, kCGImageAlphaPremultipliedLast);
        assert(context);
        CGContextDrawImage(context, CGRectMake(0, 0, 2, 1), thumbnail);
        // Allow one byte of rasterizer rounding on opaque channels.
        assert(pixels[0] >= 254 && pixels[1] == 0 && pixels[2] == 0 && pixels[3] >= 254);
        assert(pixels[4] == 0 && pixels[5] == 0 && pixels[6] >= 254 && pixels[7] >= 254);
        CGContextRelease(context); CGColorSpaceRelease(rgb); CGImageRelease(thumbnail);
        thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, (CFDictionaryRef)thumbnailOptions(@1));
        assert(thumbnail && CGImageGetWidth(thumbnail) == 1 && CGImageGetHeight(thumbnail) == 1);
        CGImageRelease(thumbnail);
        thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, (CFDictionaryRef)thumbnailOptions(@1000));
        assert(thumbnail && CGImageGetWidth(thumbnail) == 8 && CGImageGetHeight(thumbnail) == 4);
        CGImageRelease(thumbnail);
        for (id invalid in @[ @0, @-1, @0.5, @(NAN), @(INFINITY), @"2" ])
            assert(CGImageSourceCreateThumbnailAtIndex(source, 0, (CFDictionaryRef)thumbnailOptions(invalid)) == NULL);
        CGImageSourceRemoveCacheAtIndex(source, 0);
        CFRelease(source);
        puts("PASS ImageIO partial/full incremental data, owned image lifecycle, bounds and aspect-fit thumbnail pixel oracle; EXIF transform unsupported");
    }
    return 0;
}
