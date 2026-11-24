#import <AppKit/AppKit.h>
#import <CoreGraphics/CoreGraphics.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>

static unsigned destroyedReps;
@interface OwnedBitmapRep : NSBitmapImageRep
@end
@implementation OwnedBitmapRep
- (void)dealloc {
    destroyedReps++;
    [super dealloc];
}
@end

static const unsigned char expected[] = {
    255, 0, 0, 255, 0, 255, 0, 255, 0, 0, 255, 255, 255, 255, 255, 255,
    255, 0, 0, 255, 0, 255, 0, 255, 0, 0, 255, 255, 255, 255, 255, 255
};

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    OwnedBitmapRep *rep = [[OwnedBitmapRep alloc] initWithBitmapDataPlanes:NULL
            pixelsWide:4 pixelsHigh:2 bitsPerSample:8 samplesPerPixel:4
            hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace
            bytesPerRow:16 bitsPerPixel:32];
    assert(rep);
    unsigned char *bytes = [rep bitmapData];
    assert(bytes);
    memcpy(bytes, expected, sizeof(expected));
    CGImageRef image = CGImageRetain([rep CGImage]);
    assert(image && CGImageGetWidth(image) == 4 && CGImageGetHeight(image) == 2);
    [rep release];
    [pool drain];

    // Exercise allocator reuse after the bitmap owner/pool have gone away.
    pool = [NSAutoreleasePool new];
    NSMutableData *reuse = [[NSMutableData alloc] initWithLength:sizeof(expected)];
    assert(reuse);
    memset([reuse mutableBytes], 0xa5, sizeof(expected));
    unsigned char pixels[sizeof(expected)] = {0};
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixels, 4, 2, 8, 16, rgb,
            (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    assert(context);
    CGContextSetBlendMode(context, kCGBlendModeCopy);
    CGContextSetInterpolationQuality(context, kCGInterpolationNone);
    CGContextDrawImage(context, CGRectMake(0, 0, 4, 2), image);
    unsigned differences = 0;
    for (unsigned index = 0; index < sizeof(expected); index++)
        differences += pixels[index] != expected[index];
    fprintf(stderr, "BITMAP LIFETIME differences=%u rep-destroyed-before-image=%u\n",
            differences, destroyedReps);
    assert(differences == 0);
    CGContextRelease(context);
    CGColorSpaceRelease(rgb);
    CGImageRelease(image);
    [reuse release];
    [pool drain];
    assert(destroyedReps == 1);
    fprintf(stderr, "BITMAP IMAGE LIFETIME PASS retained pixels/owner teardown\n");
    return 0;
}
