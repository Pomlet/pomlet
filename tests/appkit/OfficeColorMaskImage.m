#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>

@interface NSObject (OfficeColorMaskFixture)
+ (NSImage *)imageWithRepresentedImage:(NSImage *)image maskImage:(NSImage *)mask
    maskColor:(NSColor *)color maskAboveIcon:(BOOL)above showsOverlayImages:(BOOL)overlay;
@end

static void render(NSImage *image, BOOL flipped, BOOL respect, unsigned char *pixels)
{
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef port = CGBitmapContextCreate(pixels, 32, 32, 8, 128, space,
        kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(space);
    assert(port != NULL);
    CGContextSetRGBFillColor(port, 1, 1, 1, 1);
    CGContextFillRect(port, CGRectMake(0, 0, 32, 32));
    if (flipped) {
        CGContextTranslateCTM(port, 0, 32);
        CGContextScaleCTM(port, 1, -1);
    }
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:
        [NSGraphicsContext graphicsContextWithCGContext:port flipped:flipped]];
    [image drawInRect:NSMakeRect(4, 4, 16, 16) fromRect:NSZeroRect
        operation:NSCompositingOperationCopy fraction:1 respectFlipped:respect hints:nil];
    [NSGraphicsContext restoreGraphicsState];
    CGContextRelease(port);
}

int main(void)
{
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSString *path = @"/Applications/Microsoft Word 16.113.4.app/Contents/Frameworks/CocoaUI.framework";
        assert([[NSBundle bundleWithPath:path] load]);
        Class cls = NSClassFromString(@"CUIColorMaskImage");
        assert(cls != Nil);
        NSBitmapImageRep *rep = [[[NSBitmapImageRep alloc]
            initWithBitmapDataPlanes:NULL pixelsWide:8 pixelsHigh:8 bitsPerSample:8
            samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace
            bytesPerRow:32 bitsPerPixel:32] autorelease];
        for (NSUInteger y = 0; y < 8; ++y) {
            for (NSUInteger x = 0; x < 8; ++x) {
                unsigned char *pixel = rep.bitmapData + y * rep.bytesPerRow + x * 4;
                pixel[0] = y < 4 ? 255 : 0;
                pixel[1] = 0;
                pixel[2] = y < 4 ? 0 : 255;
                pixel[3] = 255;
            }
        }
        NSImage *image = [[[NSImage alloc] initWithSize:NSMakeSize(8, 8)] autorelease];
        [image addRepresentation:rep];
        for (unsigned above = 0; above < 2; ++above) {
            NSImage *wrapped = [cls imageWithRepresentedImage:image maskImage:nil
                maskColor:nil maskAboveIcon:above showsOverlayImages:NO];
            assert(wrapped != nil && NSEqualSizes(wrapped.size, image.size));
            assert(wrapped.representations.count == image.representations.count);
            for (unsigned flipped = 0; flipped < 2; ++flipped) {
                for (unsigned respect = 0; respect < 2; ++respect) {
                    unsigned char expected[32 * 32 * 4] = {0}, actual[32 * 32 * 4] = {0};
                    render(image, flipped, respect, expected);
                    render(wrapped, flipped, respect, actual);
                    assert(memcmp(actual, expected, sizeof(actual)) == 0);
                }
            }
        }
        puts("OFFICE COLOR MASK IMAGE PASS native wrapper preserves visible pixels and drawing orientation");
    }
    return 0;
}
