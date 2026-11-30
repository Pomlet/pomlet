// Displaying all of a layer-backed view clears what it drew before, displaying part of it keeps
// the rest, and contents taken earlier stay unchanged.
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

@interface PaintView : NSView
@property(copy) NSColor *color;
@property NSRect paint;
@end

@implementation PaintView
- (void)drawRect:(NSRect)dirty {
    [self.color set];
    NSRectFill(self.paint);
}
@end

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 100, 100)
                                                       styleMask:NSWindowStyleMaskBorderless
                                                         backing:NSBackingStoreBuffered
                                                           defer:YES];
        PaintView *view = [[PaintView alloc] initWithFrame:NSMakeRect(0, 0, 40, 30)];
        [view setWantsLayer:YES];
        [[window contentView] addSubview:view];

        view.color = [NSColor redColor];
        view.paint = [view bounds];
        [view display];
        CGImageRef first = (CGImageRef) CFRetain((CFTypeRef) [[view layer] contents]);
        check(first != NULL && pixel(first, 30, 5) == 0xff0000ff, "first display");

        view.color = [NSColor blueColor];
        view.paint = NSMakeRect(0, 0, 20, 30);
        [view display];
        CGImageRef second = (CGImageRef) [[view layer] contents];
        check(pixel(second, 5, 5) == 0x0000ffff, "full display draws");
        check(pixel(second, 30, 5) == 0, "full display clears what it does not draw");
        check(pixel(first, 30, 5) == 0xff0000ff, "earlier contents unchanged");

        view.color = [NSColor greenColor];
        view.paint = [view bounds];
        [view displayRect:NSMakeRect(0, 0, 20, 30)];
        CGImageRef third = (CGImageRef) [[view layer] contents];
        check(pixel(third, 5, 5) == 0x00ff00ff, "partial display draws");
        check(pixel(third, 30, 5) == 0, "partial display keeps the rest");

        view.color = [NSColor redColor];
        [view displayRect:NSMakeRect(20, 0, 20, 30)];
        CGImageRef fourth = (CGImageRef) [[view layer] contents];
        check(pixel(fourth, 5, 5) == 0x00ff00ff, "partial display keeps earlier drawing");
        check(pixel(fourth, 30, 5) == 0xff0000ff, "second partial display draws");
        CFRelease(first);
    }
    printf("PASS LayerDisplayPixels (%u checks)\n", checks);
    return 0;
}
