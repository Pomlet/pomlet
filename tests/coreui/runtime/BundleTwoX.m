#import <AppKit/AppKit.h>

#include <assert.h>
#include <stdio.h>
#include <stdlib.h>

int main(int argc, const char** argv)
{
    assert(argc == 4);
    const unsigned dimension = (unsigned)strtoul(argv[3], NULL, 10);
    assert(dimension == 16 || dimension == 18);
    NSAutoreleasePool* pool = [NSAutoreleasePool new];
    NSBundle* bundle = [NSBundle bundleWithPath:[NSString stringWithUTF8String:argv[1]]];
    assert(bundle);
    NSData* key = [NSData dataWithContentsOfFile:
        [bundle.resourcePath stringByAppendingPathComponent:@"ResourceKey.bin"]];
    assert(key && [key length] && [key length] <= 256);
    NSString* name = [[[NSString alloc] initWithData:key encoding:NSUTF8StringEncoding] autorelease];
    assert([name hasPrefix:@"TcidAssets/"] && ![name containsString:@".."]);
    NSImage* image = [[bundle imageForResource:name] copy];
    assert(image && image.size.width == dimension && image.size.height == dimension);
    assert([image.representations count] == 1);
    NSBitmapImageRep* bitmap = [image.representations objectAtIndex:0];
    assert([bitmap isKindOfClass:[NSBitmapImageRep class]]);
    assert(bitmap.pixelsWide == dimension * 2 && bitmap.pixelsHigh == dimension * 2);
    assert(bitmap.size.width == dimension && bitmap.size.height == dimension);
    CGImageRef source = CGImageRetain(bitmap.CGImage);
    NSData* reference = [[NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[2]]] retain];
    CFDataRef actual = CGDataProviderCopyData(CGImageGetDataProvider(source));
    assert(reference && actual && CFEqual(actual, (CFDataRef)reference));
    assert(CGImageGetBitmapInfo(source) == (dimension == 16 ? kCGImageAlphaNoneSkipLast : kCGImageAlphaPremultipliedLast));
    CFRelease(actual);
    [pool drain];

    pool = [NSAutoreleasePool new];
    for (unsigned scale = 1; scale <= 2; ++scale) {
        const unsigned width = dimension * scale;
        unsigned char pixels[36 * 36 * 4] = {0};
        CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        CGContextRef context = CGBitmapContextCreate(pixels, width, width, 8, width * 4,
            space, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
        CGColorSpaceRelease(space);
        assert(context);
        CGContextScaleCTM(context, scale, scale);
        [NSGraphicsContext saveGraphicsState];
        @try {
            [NSGraphicsContext setCurrentContext:
                [NSGraphicsContext graphicsContextWithCGContext:context flipped:NO]];
            [image drawInRect:NSMakeRect(0, 0, dimension, dimension) fromRect:NSZeroRect
                operation:NSCompositingOperationSourceOver fraction:1];
        } @finally {
            [NSGraphicsContext restoreGraphicsState];
        }
        CGContextRelease(context);
        unsigned filled = 0;
        for (unsigned offset = 3; offset < width * width * 4; offset += 4)
            filled += pixels[offset] != 0;
        assert(filled > 0);
        if (dimension == 16)
            assert(filled == width * width);
        printf("BUNDLE TWOX scale=%u logical=%u pixels=%u filled=%u\n", scale, dimension, width, filled);
    }
    actual = CGDataProviderCopyData(CGImageGetDataProvider(source));
    assert(actual && CFEqual(actual, (CFDataRef)reference));
    CFRelease(actual);
    CGImageRelease(source);
    [reference release];
    [image release];
    [pool drain];
    puts("BUNDLE TWOX PASS real-only200 logical-size native-provider metadata draw copy-lifetime");
    return 0;
}
