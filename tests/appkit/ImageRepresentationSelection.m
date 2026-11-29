#import <AppKit/AppKit.h>
#include <stdio.h>
#include <stdlib.h>

static void require(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "FAIL: %s\n", message);
        exit(1);
    }
}

static NSBitmapImageRep *bitmap(NSInteger pixels) {
    NSBitmapImageRep *rep = [[[NSBitmapImageRep alloc]
        initWithBitmapDataPlanes:NULL pixelsWide:pixels pixelsHigh:pixels
        bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO
        colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0] autorelease];
    [rep setSize:NSMakeSize(16, 16)];
    return rep;
}

static void check(NSImage *image, NSRect rect, NSGraphicsContext *context,
    NSDictionary *hints, NSInteger expected) {
    NSImageRep *rep = [image bestRepresentationForRect:rect context:context hints:hints];
    require(rep != nil, "selection returns a representation");
    if ([rep pixelsWide] != expected)
        fprintf(stderr, "rect %gx%g context %d hints %d: %ld pixels, expected %ld\n", rect.size.width,
            rect.size.height, context != nil, hints != nil, (long)[rep pixelsWide], (long)expected);
    require([rep pixelsWide] == expected, "selection matches native pixel resolution");
    require(NSEqualSizes([image size], NSMakeSize(16, 16)), "selection preserves image size");
    require([[image representations] count] == 3, "selection does not create a cache");
}

int main(void) {
    @autoreleasepool {
        NSImage *image = [[[NSImage alloc] initWithSize:NSMakeSize(16, 16)] autorelease];
        require([image respondsToSelector:@selector(bestRepresentationForRect:context:hints:)],
            "representation selection API is available");
        require([image bestRepresentationForRect:NSMakeRect(0, 0, 16, 16)
            context:nil hints:nil] == nil, "empty images have no representation");
        for (NSNumber *pixels in @[@8, @16, @32])
            [image addRepresentation:bitmap([pixels integerValue])];

        CGColorSpaceRef colors = CGColorSpaceCreateDeviceRGB();
        CGContextRef port = CGBitmapContextCreate(NULL, 64, 64, 8, 64 * 4, colors,
            kCGImageAlphaPremultipliedLast);
        CGColorSpaceRelease(colors);
        require(port != NULL, "bitmap context exists");
        NSGraphicsContext *context = [NSGraphicsContext graphicsContextWithGraphicsPort:port flipped:NO];

        for (NSNumber *scale in @[@0.5, @1, @2]) {
            CGContextSaveGState(port);
            CGContextScaleCTM(port, [scale doubleValue], [scale doubleValue]);
            for (NSNumber *size in @[@4, @8, @16, @24, @48]) {
                NSRect rect = NSMakeRect(7, 9, [size doubleValue], [size doubleValue]);
                double pixels = [size doubleValue] * [scale doubleValue];
                NSInteger expected = pixels <= 8 ? 8 : pixels <= 16 ? 16 : 32;
                check(image, rect, context, nil, expected);

                NSAffineTransform *identity = [NSAffineTransform transform];
                double points = [size doubleValue];
                expected = points <= 8 ? 8 : points <= 16 ? 16 : 32;
                check(image, rect, context, @{NSImageHintCTM:identity}, expected);
                check(image, rect, nil, nil, expected);
            }
            CGContextRestoreGState(port);
        }

        NSAffineTransform *doubleScale = [NSAffineTransform transform];
        [doubleScale scaleBy:2];
        check(image, NSMakeRect(0, 0, 16, 16), nil, @{NSImageHintCTM:doubleScale}, 32);
        // No source says which representation macOS picks for an empty rect, so that case is not checked.
        check(image, NSMakeRect(0, 0, 4, 64), nil, nil, 32);
        CGContextRelease(port);
        puts("PASS: image representation selection");
    }
    return 0;
}
