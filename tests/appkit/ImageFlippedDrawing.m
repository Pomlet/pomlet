#import <AppKit/AppKit.h>
#import <CoreGraphics/CoreGraphics.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>

static NSImage *pattern(void) {
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
            pixelsWide:8 pixelsHigh:8 bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES
            isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:32 bitsPerPixel:32];
    assert(rep != nil);
    unsigned char *pixels = rep.bitmapData;
    for (unsigned y = 0; y < 8; y++) {
        for (unsigned x = 0; x < 8; x++) {
            unsigned char *pixel = pixels + (y * 8 + x) * 4;
            pixel[0] = y < 4 ? 255 : 0;
            pixel[1] = 0;
            pixel[2] = y < 4 ? 0 : 255;
            pixel[3] = 255;
        }
    }

    NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(8, 8)];
    [image addRepresentation:rep];
    [rep release];
    return image;
}

static NSImage *handlerPattern(BOOL flipped) {
    return [[NSImage imageWithSize:NSMakeSize(8, 8) flipped:flipped drawingHandler:^BOOL(NSRect rect) {
        NSGraphicsContext *context = [NSGraphicsContext currentContext];
        assert(context.isFlipped == flipped);
        CGContextRef port = context.CGContext;
        CGContextSetRGBFillColor(port, 1, 0, 0, 1);
        CGContextFillRect(port, CGRectMake(0, 0, 8, 4));
        CGContextSetRGBFillColor(port, 0, 0, 1, 1);
        CGContextFillRect(port, CGRectMake(0, 4, 8, 4));
        return YES;
    }] retain];
}

static void checkDrawing(NSImage *image, unsigned kind, BOOL flipped, BOOL respect, unsigned crop) {
    // Pixel rows observed on native AppKit, including the translated rectangle
    // and the bottom half selected by the source rectangle.
    const char *nativeRows = !flipped ? (crop == 1 ? "............BBBBBBBB...." : "............RRRRBBBB....")
            : crop == 1 ? "....BBBBBBBB............"
            : respect ? "....RRRRBBBB............" : "....BBBBRRRR............";
    char expected[25];
    strcpy(expected, nativeRows);
    // The unflipped handler paints red at the bottom rather than the top.
    if (kind == 1) {
        for (unsigned i = 0; i < 24; i++)
            expected[i] = expected[i] == 'R' ? 'B' : expected[i] == 'B' ? 'R' : '.';
    }
    unsigned char pixels[32 * 24 * 4] = {0};
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef port = CGBitmapContextCreate(pixels, 32, 24, 8, 32 * 4, space,
            kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(space);
    assert(port != NULL);
    if (flipped) {
        CGContextTranslateCTM(port, 0, 24);
        CGContextScaleCTM(port, 1, -1);
    }
    CGAffineTransform before = CGContextGetCTM(port);
    NSGraphicsContext *context = [NSGraphicsContext graphicsContextWithCGContext:port flipped:flipped];
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:context];
    [image drawInRect:NSMakeRect(3, 4, 12, 8)
            fromRect:crop == 0 ? NSZeroRect : crop == 1 ? NSMakeRect(0, 0, 8, 4) : NSMakeRect(2, 2, 4, 4)
            operation:NSCompositingOperationCopy fraction:1 respectFlipped:respect hints:nil];
    assert([NSGraphicsContext currentContext] == context);
    assert(context.isFlipped == flipped);
    [NSGraphicsContext restoreGraphicsState];
    assert(CGAffineTransformEqualToTransform(before, CGContextGetCTM(port)));

    char actual[25] = {0};
    for (unsigned y = 0; y < 24; y++) {
        unsigned char *pixel = pixels + (y * 32 + 8) * 4;
        // Compare orientation without requiring the same interpolation kernel
        // at the red/blue boundary of an enlarged source crop.
        actual[y] = pixel[3] < 128 ? '.' : pixel[0] > pixel[2] ? 'R' : pixel[2] > pixel[0] ? 'B' : '?';
    }
    fprintf(stderr, "kind=%u flip=%d respect=%d crop=%u rows=%s expected=%s\n",
            kind, flipped, respect, crop, actual, expected);
    assert(strcmp(actual, expected) == 0);
    CGContextRelease(port);
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        for (unsigned kind = 0; kind < 3; kind++) {
            NSImage *image = kind == 0 ? pattern() : handlerPattern(kind == 2);
            for (unsigned flipped = 0; flipped < 2; flipped++)
                for (unsigned respect = 0; respect < 2; respect++)
                    for (unsigned crop = 0; crop < 3; crop++)
                        checkDrawing(image, kind, flipped, respect, crop);
            [image release];
        }
        puts("PASS image orientation, source crop, destination placement and caller context");
    }
}
