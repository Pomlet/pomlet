#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>

static void checkSize(NSInteger width, NSInteger height) {
    NSBitmapImageRep *source = [[[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
        pixelsWide:width pixelsHigh:height bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES
        isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:width * 4 bitsPerPixel:32] autorelease];
    assert(source != nil);
    for (NSInteger y = 0; y < height; y++) {
        for (NSInteger x = 0; x < width; x++) {
            unsigned char *p = source.bitmapData + y * source.bytesPerRow + x * 4;
            p[0] = 17; p[1] = 83; p[2] = 191; p[3] = 255;
        }
    }
    NSData *data = source.TIFFRepresentation;
    assert(data != nil && data.length > 0);
    NSBitmapImageRep *decoded = [[[NSBitmapImageRep alloc] initWithData:data] autorelease];
    fprintf(stderr, "TIFF DIMENSIONS expected=%ldx%ld decoded=%ldx%ld\n",
        (long)width, (long)height, (long)decoded.pixelsWide, (long)decoded.pixelsHigh);
    assert(decoded != nil && decoded.pixelsWide == width && decoded.pixelsHigh == height);
    unsigned char *pixels = calloc(width * height, 4);
    assert(pixels != NULL);
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixels, width, height, 8, width * 4, rgb,
        kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(rgb);
    assert(context != NULL);
    CGContextDrawImage(context, CGRectMake(0, 0, width, height), decoded.CGImage);
    for (NSInteger i = 0; i < width * height; i++)
        assert(pixels[i * 4] == 17 && pixels[i * 4 + 1] == 83 && pixels[i * 4 + 2] == 191 && pixels[i * 4 + 3] == 255);
    CGContextRelease(context);
    free(pixels);
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        checkSize(65535, 1);
        checkSize(65536, 1);
        checkSize(1, 65535);
        checkSize(1, 65536);
        puts("TIFF DIMENSION BOUNDARY PASS 16-bit and 32-bit dimensions with decoded pixels");
    }
    return 0;
}
