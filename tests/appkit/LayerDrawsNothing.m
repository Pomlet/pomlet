// A layer-backed view whose class does not override -drawRect: gets no layer contents when it is
// displayed, and the window still shows its subviews and what is under it. What was drawn into it
// through -lockFocus stays in its contents through a redraw of part of it.
#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#include "X11WindowPixels.h"

@interface FilledView : NSView
@property(copy) NSColor *color;
@end

@implementation FilledView
- (void)drawRect:(NSRect)dirty {
    [self.color setFill];
    NSRectFill(self.bounds);
}
@end

static void pump(NSWindow *window) {
    for (int i = 0; i < 10; i++) {
        [window displayIfNeeded];
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
    }
}

// The colour at (x, y) from the window's top left.
static uint32_t windowPixel(NSWindow *window, unsigned x, unsigned y) {
    static uint32_t pixels[96 * 64];
    X11WindowReadRGB(window, 96, 64, pixels);
    return pixels[y * 96 + x];
}

// The colour at (x, y) from the bottom left of a layer's contents.
static uint32_t contentsPixel(CALayer *layer, unsigned x, unsigned y) {
    CGImageRef image = (CGImageRef) layer.contents;
    size_t width = CGImageGetWidth(image), height = CGImageGetHeight(image);
    uint32_t *pixels = calloc(width * height, 4);
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixels, width, height, 8, width * 4, space,
                                                 kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
    CGContextDrawImage(context, CGRectMake(0, 0, width, height), image);
    uint32_t color = pixels[(height - 1 - y * height / 48) * width + x * width / 80] & 0xffffff;
    CGContextRelease(context);
    CGColorSpaceRelease(space);
    free(pixels);
    return color;
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 96, 64)
                                                       styleMask:NSWindowStyleMaskBorderless
                                                         backing:NSBackingStoreBuffered
                                                           defer:NO];
        window.releasedWhenClosed = NO;
        FilledView *root = [[FilledView alloc] initWithFrame:NSMakeRect(0, 0, 96, 64)];
        root.color = [NSColor whiteColor];
        root.wantsLayer = YES;
        window.contentView = root;
        NSView *container = [[NSView alloc] initWithFrame:NSMakeRect(8, 8, 80, 48)];
        [root addSubview:container];
        FilledView *child = [[FilledView alloc] initWithFrame:NSMakeRect(4, 4, 20, 20)];
        child.color = [NSColor redColor];
        [container addSubview:child];
        [window orderFront:nil];
        pump(window);

        assert(container.layer != nil);
        assert(container.layer.contents == nil);
        assert(windowPixel(window, 20, 44) == 0xff0000);
        assert(windowPixel(window, 60, 20) == 0xffffff);

        [container lockFocus];
        [[NSColor blueColor] setFill];
        NSRectFill(NSMakeRect(40, 30, 20, 10));
        [container unlockFocus];
        [container setNeedsDisplayInRect:NSMakeRect(0, 0, 10, 10)];
        pump(window);
        assert(container.layer.contents != nil);
        assert(contentsPixel(container.layer, 50, 35) == 0x0000ff);

        printf("LAYER DRAWS NOTHING PASS\n");
    }
    return 0;
}
