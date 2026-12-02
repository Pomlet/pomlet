// Drawing into a layer-backed view between -lockFocus and -unlockFocus becomes the layer's
// contents, a later lockFocus keeps what was drawn before, and contents taken earlier stay unchanged.
// Contents nothing else holds are drawn into again instead of being copied.
#import <AppKit/AppKit.h>
#include <stdio.h>

static unsigned checks;
static void check(BOOL value, const char *name) {
    if (!value) {
        fprintf(stderr, "FAIL %s\n", name);
        exit(1);
    }
    ++checks;
}

// The colour at (x, y) from the bottom left of an image, as 0xRRGGBBAA.
static unsigned pixel(CGImageRef image, int x, int y) {
    unsigned char rgba[4] = {0};
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(rgba, 1, 1, 8, 4, space, kCGImageAlphaPremultipliedLast);
    CGContextDrawImage(context, CGRectMake(-x, -y, CGImageGetWidth(image), CGImageGetHeight(image)), image);
    CGContextRelease(context);
    CGColorSpaceRelease(space);
    return (unsigned) rgba[0] << 24 | rgba[1] << 16 | rgba[2] << 8 | rgba[3];
}

static void *focusPixels;

static void fill(NSView *view, NSColor *color, NSRect rect) {
    @autoreleasepool {
        [view lockFocus];
        focusPixels = CGBitmapContextGetData([[NSGraphicsContext currentContext] graphicsPort]);
        [color set];
        NSRectFill(rect);
        [view unlockFocus];
    }
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 100, 100)
                                                       styleMask:NSWindowStyleMaskBorderless
                                                         backing:NSBackingStoreBuffered
                                                           defer:YES];
        NSView *view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 40, 30)];
        [view setWantsLayer:YES];
        [[window contentView] addSubview:view];

        fill(view, [NSColor redColor], NSMakeRect(0, 0, 20, 30));
        CGImageRef first = (CGImageRef) CFRetain((CFTypeRef) [[view layer] contents]);
        check(first != NULL && CGImageGetWidth(first) == 40 && CGImageGetHeight(first) == 30, "contents size");
        check(pixel(first, 5, 5) == 0xff0000ff, "drawn pixel");
        check(pixel(first, 30, 5) == 0, "undrawn pixel is clear");

        fill(view, [NSColor blueColor], NSMakeRect(20, 0, 20, 30));
        CGImageRef second = (CGImageRef) [[view layer] contents];
        check(second != first, "new contents");
        check(pixel(second, 5, 5) == 0xff0000ff, "earlier drawing kept");
        check(pixel(second, 30, 5) == 0x0000ffff, "new drawing");
        check(pixel(first, 30, 5) == 0, "earlier contents unchanged");

        [view setFrameSize:NSMakeSize(50, 30)];
        fill(view, [NSColor greenColor], NSMakeRect(40, 0, 10, 30));
        CGImageRef resized = (CGImageRef) [[view layer] contents];
        check(CGImageGetWidth(resized) == 50, "resized contents");
        check(pixel(resized, 45, 5) == 0x00ff00ff, "drawing after resize");
        CFRelease(first);

        void *drawnPixels = focusPixels;
        fill(view, [NSColor blueColor], NSMakeRect(0, 0, 10, 30));
        check(focusPixels == drawnPixels, "unshared contents drawn into again");
        @autoreleasepool {
            CGImageRef current = (CGImageRef) [[view layer] contents];
            check(pixel(current, 5, 5) == 0x0000ffff && pixel(current, 45, 5) == 0x00ff00ff,
                  "drawing into them again keeps the rest");
        }
    }
    printf("PASS LayerFocusPixels (%u checks)\n", checks);
    return 0;
}
