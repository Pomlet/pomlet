#import <AppKit/AppKit.h>
#import <ImageIO/ImageIO.h>
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

// Exercise the existing Onyx provider entry point independently of the
// separate, currently unimplemented ImageIO provider wrapper.
@interface NSObject (TIFFSourceFactory)
+ (id)newImageSourceWithDataProvider:(id)provider options:(CFDictionaryRef)options;
@end

static void releaseBytes(void *info, const void *bytes, size_t size)
{
    (*(unsigned *)info)++;
    free((void *)bytes);
}

static void checkImage(CGImageSourceRef source)
{
    assert(source && CGImageSourceGetCount(source) == 1);
    CGImageRef image = CGImageSourceCreateImageAtIndex(source, 0, NULL);
    assert(image && CGImageGetWidth(image) == 1024 && CGImageGetHeight(image) == 1024);
    assert(CGImageGetBitsPerPixel(image) == 32);
    CFDataRef pixels = CGDataProviderCopyData(CGImageGetDataProvider(image));
    assert(pixels && CFDataGetLength(pixels) >= 4096 * 1024);
    const UInt8 *p = CFDataGetBytePtr(pixels);
    assert(p[0] == 23 && p[1] == 107 && p[2] == 211 && p[3] == 255);
    CFRelease(pixels);
    CGImageRelease(image);
}

int main(void)
{
    @autoreleasepool {
        NSBitmapImageRep *bitmap = [[[NSBitmapImageRep alloc]
            initWithBitmapDataPlanes:NULL pixelsWide:1024 pixelsHigh:1024
            bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO
            colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:4096 bitsPerPixel:32] autorelease];
        assert(bitmap);
        for (NSUInteger i = 0; i < 1024 * 1024; ++i) {
            unsigned char *p = bitmap.bitmapData + i * 4;
            p[0] = 23; p[1] = 107; p[2] = 211; p[3] = 255;
        }
        NSData *encoded = [bitmap.TIFFRepresentation copy];
        assert(encoded.length > 4 * 1024 * 1024);
        NSMutableData *mutable = [encoded mutableCopy];
        CGImageSourceRef source = CGImageSourceCreateWithData((CFDataRef)mutable, NULL);
        memset(mutable.mutableBytes, 0, mutable.length);
        checkImage(source);
        CFRelease(source);
        [mutable release];

        unsigned releases = 0;
        void *bytes = malloc(encoded.length);
        assert(bytes);
        memcpy(bytes, encoded.bytes, encoded.length);
        CGDataProviderRef provider = CGDataProviderCreateWithData(&releases, bytes, encoded.length, releaseBytes);
        source = (CGImageSourceRef)[NSClassFromString(@"O2ImageSource")
            newImageSourceWithDataProvider:(id)provider options:NULL];
        CGDataProviderRelease(provider);
        assert(releases == 0);
        checkImage(source);
        CFRelease(source);
        assert(releases == 1);

        NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:
            [@"pomlet-tiff-" stringByAppendingString:[[NSUUID UUID] UUIDString]]];
        assert([encoded writeToFile:path atomically:NO]);
        source = CGImageSourceCreateWithURL((CFURLRef)[NSURL fileURLWithPath:path], NULL);
        assert(unlink(path.fileSystemRepresentation) == 0);
        checkImage(source);
        CFRelease(source);

        NSTimeInterval started = [NSDate timeIntervalSinceReferenceDate];
        for (unsigned i = 0; i < 200; ++i) {
            @autoreleasepool {
                source = CGImageSourceCreateWithData((CFDataRef)encoded, NULL);
                assert(source && CGImageSourceGetCount(source) == 1);
                CFRelease(source);
            }
        }
        printf("TIFF SOURCE mutableSnapshot=1 callbackLifetime=1 fileSnapshot=1 opens=200 bytes=%lu seconds=%.6f\n",
            (unsigned long)encoded.length, [NSDate timeIntervalSinceReferenceDate] - started);
        [encoded release];
    }
    return 0;
}
