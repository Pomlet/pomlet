#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>
#include "X11WindowPixels.h"

@interface ViewportWindowDocument : NSView
@end
@implementation ViewportWindowDocument
- (void)drawRect:(NSRect)dirty {
    [[NSColor redColor] setFill];
    NSRectFill(NSMakeRect(0, 0, 24, 24));
    [[NSColor blueColor] setFill];
    NSRectFill(NSMakeRect(24, 0, 24, 24));
}
@end

@interface ViewportWindowRoot : NSView
@property BOOL rootFlipped;
@end
@implementation ViewportWindowRoot
- (BOOL)isFlipped { return self.rootFlipped; }
- (void)drawRect:(NSRect)dirty {
    [[NSColor whiteColor] setFill];
    NSRectFill(self.bounds);
}
@end

static void checkX11Pixels(NSWindow *window, NSUInteger expectedRed, NSUInteger expectedBlue) {
    uint32_t pixels[96 * 64];
    X11WindowReadRGB(window, 96, 64, pixels);
    NSUInteger red = 0, blue = 0;
    for (NSUInteger i = 0; i < 96 * 64; i++) {
        red += pixels[i] == 0xff0000;
        blue += pixels[i] == 0x0000ff;
    }
    fprintf(stderr, "CLIP X11 red=%lu blue=%lu\n", (unsigned long)red, (unsigned long)blue);
    assert(red == expectedRed && blue == expectedBlue);
}

static void checkWindow(BOOL flipped, BOOL layered, NSUInteger viewportMode) {
    NSWindow *window = [[[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 96, 64)
        styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO] autorelease];
    window.releasedWhenClosed = NO;
    ViewportWindowRoot *root = [[[ViewportWindowRoot alloc] initWithFrame:NSMakeRect(0, 0, 96, 64)] autorelease];
    root.rootFlipped = flipped;
    window.contentView = root;
    NSView *parent = [[[NSView alloc] initWithFrame:NSMakeRect(12, 8, 64, 40)] autorelease];
    parent.wantsLayer = layered;
    [root addSubview:parent];
    BOOL scrollContainer = (viewportMode & 1) != 0;
    BOOL initiallyEmpty = (viewportMode & 2) != 0;
    NSRect viewportFrame = NSMakeRect(8, 4, 24, 24);
    NSClipView *clip = [[[NSClipView alloc] initWithFrame:initiallyEmpty ? NSZeroRect : viewportFrame] autorelease];
    clip.clipsToBounds = YES;
    clip.drawsBackground = NO;
    clip.documentView = [[[ViewportWindowDocument alloc] initWithFrame:NSMakeRect(0, 0, 48, 24)] autorelease];
    NSView *viewport = clip;
    if (scrollContainer) {
        NSScrollView *scroll = [[[NSScrollView alloc] initWithFrame:clip.frame] autorelease];
        scroll.borderType = NSNoBorder;
        scroll.contentView = clip;
        [parent addSubview:scroll];
        viewport = scroll;
    } else {
        [parent addSubview:clip];
    }
    [window orderFront:nil];
    if (initiallyEmpty) {
        [window display];
        viewport.frame = viewportFrame;
    }
    for (NSUInteger scrolled = 0; scrolled < 2; scrolled++) {
        [clip scrollToPoint:NSMakePoint(scrolled * 12, 0)];
        [window displayIfNeeded];
        CGContextRef backing = window.graphicsContext.CGContext;
        CGImageRef image = CGBitmapContextCreateImage(backing);
        assert(image != NULL);
        unsigned char pixels[96 * 64 * 4] = {0};
        CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
        CGContextRef context = CGBitmapContextCreate(pixels, 96, 64, 8, 96 * 4, rgb,
            kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
        CGColorSpaceRelease(rgb);
        CGContextDrawImage(context, CGRectMake(0, 0, 96, 64), image);
        CGImageRelease(image);
        NSUInteger red = 0, blue = 0;
        for (NSUInteger i = 0; i < 96 * 64; i++) {
            unsigned char *p = pixels + i * 4;
            red += p[0] > 240 && p[1] < 20 && p[2] < 20 && p[3] > 240;
            blue += p[0] < 20 && p[1] < 20 && p[2] > 240 && p[3] > 240;
        }
        CGContextRelease(context);
        fprintf(stderr, "CLIP WINDOW flipped=%d layered=%d viewport=%lu scrolled=%lu red=%lu blue=%lu\n",
            flipped, layered, (unsigned long)viewportMode, (unsigned long)scrolled, (unsigned long)red, (unsigned long)blue);
        assert(red == (24 - scrolled * 12) * 24 && blue == scrolled * 12 * 24);
        checkX11Pixels(window, (24 - scrolled * 12) * 24, scrolled * 12 * 24);
    }
    [window orderOut:nil];
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        for (NSUInteger flipped = 0; flipped < 2; flipped++) {
            for (NSUInteger layered = 0; layered < 2; layered++) {
                for (NSUInteger scroll = 0; scroll < 4; scroll++)
                    checkWindow(flipped, layered, scroll);
            }
        }
        puts("CLIP VIEW WINDOW PIXELS PASS nested viewport, scrolling, flipped roots and layers");
    }
    return 0;
}
