#import <AppKit/AppKit.h>
#include <assert.h>
#include <math.h>
#include <stdio.h>

static NSBitmapImageRep *bitmap(void) {
    NSBitmapImageRep *rep = [[[NSBitmapImageRep alloc]
        initWithBitmapDataPlanes:NULL pixelsWide:4 pixelsHigh:4 bitsPerSample:8
        samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace
        bytesPerRow:16 bitsPerPixel:32] autorelease];
    assert(rep != nil);
    for (NSUInteger i = 0; i < 16; i++) {
        unsigned char *p = rep.bitmapData + i * 4;
        p[0] = p[3] = 255;
        p[1] = p[2] = 0;
    }
    return rep;
}

static void checkRed(NSImage *image) {
    unsigned char pixels[4 * 4 * 4] = {0};
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixels, 4, 4, 8, 16, rgb,
        kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(rgb);
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:[NSGraphicsContext graphicsContextWithCGContext:context flipped:NO]];
    [image drawInRect:NSMakeRect(0, 0, 4, 4) fromRect:NSZeroRect
        operation:NSCompositingOperationCopy fraction:1];
    [NSGraphicsContext restoreGraphicsState];
    for (NSUInteger i = 0; i < 16; i++)
        assert(pixels[i * 4] == 255 && pixels[i * 4 + 1] == 0 && pixels[i * 4 + 2] == 0 && pixels[i * 4 + 3] == 255);
    CGContextRelease(context);
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSBitmapImageRep *rep = bitmap();
        NSImage *image = [[[NSImage alloc] initWithSize:NSMakeSize(4, 4)] autorelease];
        [image addRepresentation:rep];
        assert(image.isValid);
        assert(image.representations.count == 1 && image.representations[0] == rep);
        checkRed(image);
        NSImage *decoded = [[[NSImage alloc] initWithData:[rep TIFFRepresentation]] autorelease];
        assert(decoded != nil && decoded.isValid);
        checkRed(decoded);

        NSImage *empty = [[[NSImage alloc] initWithSize:NSMakeSize(4, 4)] autorelease];
        assert(empty.representations.count == 0 && empty.isValid);
        assert(empty.representations.count == 1);
        NSImageRep *cache = empty.representations[0];
        assert(empty.isValid && empty.representations[0] == cache);
        [empty removeRepresentation:cache];
        assert(empty.representations.count == 0 && empty.isValid);
        assert(empty.representations.count == 1);

        __block NSUInteger draws = 0;
        NSImage *procedural = [NSImage imageWithSize:NSMakeSize(4, 4) flipped:NO drawingHandler:^BOOL(NSRect rect) {
            draws++;
            [[NSColor redColor] setFill];
            NSRectFill(rect);
            return YES;
        }];
        assert(procedural.isValid && draws == 0);
        checkRed(procedural);
        assert(draws > 0);
        const NSSize invalid[] = {{0, 0}, {-1, 4}, {4, 0}, {NAN, 4}, {INFINITY, 4}};
        for (NSUInteger i = 0; i < sizeof(invalid) / sizeof(invalid[0]); i++) {
            NSImage *invalidImage = [[[NSImage alloc] initWithSize:invalid[i]] autorelease];
            assert(!invalidImage.isValid && invalidImage.representations.count == 0);
        }
        puts("IMAGE VALIDITY PASS bitmap and decoded pixels, procedural drawing, cache creation and invalid sizes");
    }
    return 0;
}
