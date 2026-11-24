#import <AppKit/AppKit.h>
#include <stdio.h>
#include <stdlib.h>

static void check(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "IMAGE TINT FAIL %s\n", message);
        exit(28);
    }
}

static NSBitmapImageRep *bitmap(void) {
    return [[[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
            pixelsWide:8 pixelsHigh:8 bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES
            isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:32 bitsPerPixel:32] autorelease];
}

static NSImageView *view(NSImage *image) {
    NSImageView *result = [[[NSImageView alloc] initWithFrame:NSMakeRect(0, 0, 8, 8)] autorelease];
    result.image = image;
    result.imageScaling = NSImageScaleNone;
    result.appearance = [NSAppearance appearanceNamed:NSAppearanceNameAqua];
    return result;
}

static NSBitmapImageRep *render(NSImageView *view) {
    NSBitmapImageRep *result = bitmap();
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:[NSGraphicsContext graphicsContextWithBitmapImageRep:result]];
    CGContextRef port = [[NSGraphicsContext currentContext] CGContext];
    CGContextSetRGBFillColor(port, 0, 1, 0, 1);
    CGContextFillRect(port, CGRectMake(0, 0, 8, 8));
    // Native NSImageView uses a layer; its cell exposes the same drawing path
    // for a bitmap regression without creating a visible test window.
    [[view effectiveAppearance] performAsCurrentDrawingAppearance:^{
        [[view cell] drawWithFrame:view.bounds inView:view];
    }];
    [NSGraphicsContext restoreGraphicsState];
    return result;
}

static void pixel(NSBitmapImageRep *image, int x, int red, int green, int blue) {
    unsigned char *p = image.bitmapData + 4 * image.bytesPerRow + 4 * x;
    if (abs(p[0] - red) > 2 || abs(p[1] - green) > 2 || abs(p[2] - blue) > 2 || p[3] < 253) {
        fprintf(stderr, "x=%d actual=%u,%u,%u,%u expected=%d,%d,%d,255\n",
                x, p[0], p[1], p[2], p[3], red, green, blue);
        check(NO, "template tint pixels");
    }
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSBitmapImageRep *source = bitmap();
        for (int y = 0; y < 8; y++) {
            for (int x = 0; x < 8; x++) {
                unsigned char alpha = x < 3 ? 255 : (x < 6 ? 128 : 0);
                unsigned char *p = source.bitmapData + y * source.bytesPerRow + x * 4;
                p[0] = alpha; p[1] = p[2] = 0; p[3] = alpha;
            }
        }
        NSImage *image = [[[NSImage alloc] initWithSize:NSMakeSize(8, 8)] autorelease];
        [image addRepresentation:source];
        image.template = YES;
        NSImageView *first = view(image);
        check([first respondsToSelector:@selector(setContentTintColor:)], "content tint API exists");
        check(first.contentTintColor == nil, "default tint property is nil");
        [first setNeedsDisplay:NO];
        first.contentTintColor = [NSColor blueColor];
        NSBitmapImageRep *result = render(first);
        pixel(result, 1, 0, 0, 255);
        pixel(result, 4, 0, 127, 128);
        pixel(result, 7, 0, 255, 0);

        NSImageView *second = view(image);
        second.contentTintColor = [NSColor redColor];
        pixel(render(second), 1, 255, 0, 0);
        pixel(render(first), 1, 0, 0, 255);
        check(image.isTemplate && source.bitmapData[0] == 255 && source.bitmapData[3] == 255,
                "views do not mutate shared image pixels or template state");

        first.contentTintColor = [[NSColor blueColor] colorWithAlphaComponent:0.5];
        result = render(first);
        pixel(result, 1, 0, 127, 128);
        pixel(result, 4, 0, 191, 64);
        pixel(result, 7, 0, 255, 0);
        first.contentTintColor = nil;
        pixel(render(first), 1, 0, 127, 0);
        first.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
        pixel(render(first), 1, 140, 255, 140);

        NSImage *ordinary = [[[NSImage alloc] initWithSize:NSMakeSize(8, 8)] autorelease];
        [ordinary addRepresentation:source];
        NSImageView *untinted = view(ordinary);
        untinted.contentTintColor = [NSColor blueColor];
        result = render(untinted);
        pixel(result, 1, 255, 0, 0);
        pixel(result, 4, 128, 127, 0);
        pixel(result, 7, 0, 255, 0);
        puts("IMAGE TINT PASS template pixels, alpha, shared images, regular images, clearing, appearance");
    }
    return 0;
}
