#import <AppKit/AppKit.h>

#include <assert.h>
#include <stdio.h>
#include <string.h>

int main(int argc, const char** argv)
{
    assert(argc == 2 || argc == 3);
    NSAutoreleasePool* pool = [NSAutoreleasePool new];
    NSBundle* bundle = [NSBundle bundleWithPath:[NSString stringWithUTF8String:argv[1]]];
    assert(bundle);
    const BOOL precedence = argc == 3 && !strcmp(argv[2], "--precedence");
    NSString* keyDirectory = argc == 3 && !precedence ?
        [NSString stringWithUTF8String:argv[2]] : bundle.resourcePath;
    static const unsigned dimensions[] = {20, 18, 16};
    NSMutableArray* retained = [NSMutableArray new];

    for (unsigned index = 0; index < 3; ++index) {
        NSString* filename = [NSString stringWithFormat:@"ResourceKey-%u.bin", index];
        NSData* key = [NSData dataWithContentsOfFile:
            [keyDirectory stringByAppendingPathComponent:filename]];
        assert(key && [key length] && [key length] <= 256);
        NSString* name = [[[NSString alloc] initWithData:key encoding:NSUTF8StringEncoding] autorelease];
        assert([name hasPrefix:@"TcidAssets/"] && ![name containsString:@".."]);
        NSImage* image = [bundle imageForResource:name];
        if (precedence && index == 1) {
            assert(image && image.size.width == 1 && image.size.height == 1);
            assert([image.representations count] > 0);
            [retained release];
            [pool drain];
            puts("BUNDLE IMAGE FILE PRECEDENCE PASS ordinary1px-file-before-same-catalog-name");
            return 0;
        }
        assert(image && image.size.width == dimensions[index] && image.size.height == dimensions[index]);
        assert([image.representations count] > 0);
        for (NSImageRep* representation in image.representations) {
            assert(representation.size.width == dimensions[index]);
            assert(representation.size.height == dimensions[index]);
            assert(representation.pixelsWide == dimensions[index] || representation.pixelsWide == 2 * dimensions[index]);
            assert(representation.pixelsHigh == representation.pixelsWide);
        }
        NSImage* copy = [image copy];
        [retained addObject:copy];
        [copy release];
    }
    assert(![bundle imageForResource:@"TcidAssets/pomlet-no-such-resource"]);
    [pool drain];

    pool = [NSAutoreleasePool new];
    for (unsigned index = 0; index < 3; ++index) {
        NSImage* image = [retained objectAtIndex:index];
        unsigned char pixels[20 * 20 * 4] = {0};
        CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        const size_t dimension = dimensions[index];
        CGContextRef context = CGBitmapContextCreate(pixels, dimension, dimension, 8, dimension * 4,
            space, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
        CGColorSpaceRelease(space);
        assert(context);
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
        size_t filled = 0;
        for (size_t offset = 3; offset < dimension * dimension * 4; offset += 4)
            filled += pixels[offset] != 0;
        assert(index ? filled > 0 : filled == 0);
        printf("BUNDLE IMAGE index=%u points=%u representations=%lu filled=%zu\n",
            index, dimensions[index], (unsigned long)[image.representations count], filled);
    }
    [retained release];
    [pool drain];
    puts("BUNDLE IMAGE PASS real-representations nil-unknown copy-pool-survival transparent-and-positive-crops");
    return 0;
}
