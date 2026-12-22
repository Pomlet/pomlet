// A change to a layer of a software layer tree redraws the window only where the layer was and is: the
// opaque view under the tree is asked to draw that area, not the whole tree's view. The window shows the
// change, and where a layer moved away from or left the tree, what is under it. The first change after
// a display that composed the tree may still redraw all of it, as that display left no measure behind.
#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#include <assert.h>
#include <stdio.h>
#include "X11WindowPixels.h"

@interface BackgroundView : NSView
@property NSRect drawn;
@end

@implementation BackgroundView
- (BOOL)isOpaque {
    return YES;
}

- (void)drawRect:(NSRect)dirty {
    self.drawn = NSUnionRect(self.drawn, dirty);
    [[NSColor whiteColor] setFill];
    NSRectFill(dirty);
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

static void change(void (^block)(void)) {
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    block();
    [CATransaction commit];
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 96, 64)
                                                       styleMask:NSWindowStyleMaskBorderless
                                                         backing:NSBackingStoreBuffered
                                                           defer:NO];
        window.releasedWhenClosed = NO;
        BackgroundView *background = [[BackgroundView alloc] initWithFrame:NSMakeRect(0, 0, 96, 64)];
        window.contentView = background;
        NSView *host = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 96, 64)];
        host.wantsLayer = YES;
        [background addSubview:host];
        CALayer *spot = [CALayer layer];
        spot.frame = CGRectMake(8, 8, 16, 16);
        spot.backgroundColor = CGColorCreateGenericRGB(1, 0, 0, 1);
        [host.layer addSublayer:spot];
        [window orderFront:nil];
        pump(window);
        assert(windowPixel(window, 16, 48) == 0xff0000);
        change(^{ spot.backgroundColor = CGColorCreateGenericRGB(0, 1, 0, 1); });
        pump(window);
        assert(windowPixel(window, 16, 48) == 0x00ff00);

        background.drawn = NSZeroRect;
        change(^{ spot.backgroundColor = CGColorCreateGenericRGB(0, 0, 1, 1); });
        pump(window);
        fprintf(stderr, "colour change drew %s\n", NSStringFromRect(background.drawn).UTF8String);
        assert(windowPixel(window, 16, 48) == 0x0000ff);
        assert(NSContainsRect(NSMakeRect(8, 8, 16, 16), background.drawn));
        assert(!NSIsEmptyRect(background.drawn));

        background.drawn = NSZeroRect;
        change(^{ spot.position = CGPointMake(68, 38); });
        pump(window);
        fprintf(stderr, "move drew %s\n", NSStringFromRect(background.drawn).UTF8String);
        assert(windowPixel(window, 16, 48) == 0xffffff);
        assert(windowPixel(window, 68, 26) == 0x0000ff);
        assert(NSContainsRect(NSUnionRect(NSMakeRect(8, 8, 16, 16), NSMakeRect(60, 30, 16, 16)), background.drawn));

        background.drawn = NSZeroRect;
        change(^{ [spot removeFromSuperlayer]; });
        pump(window);
        fprintf(stderr, "removal drew %s\n", NSStringFromRect(background.drawn).UTF8String);
        assert(windowPixel(window, 68, 26) == 0xffffff);
        assert(NSContainsRect(NSMakeRect(60, 30, 16, 16), background.drawn));

        printf("LAYER TREE DAMAGE PASS\n");
    }
    return 0;
}
