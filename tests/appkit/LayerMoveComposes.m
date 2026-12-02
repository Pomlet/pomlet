// A layer-backed view that only moves is not drawn again: the window shows what it drew at
// its new position, and the area it left shows what is under it.
#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>
#include "X11WindowPixels.h"

@interface CountingView : NSView
@property(copy) NSColor *color;
@property unsigned draws;
@end

@implementation CountingView
- (void)drawRect:(NSRect)dirty {
    self.draws++;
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

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 96, 64)
                                                       styleMask:NSWindowStyleMaskBorderless
                                                         backing:NSBackingStoreBuffered
                                                           defer:NO];
        window.releasedWhenClosed = NO;
        CountingView *root = [[CountingView alloc] initWithFrame:NSMakeRect(0, 0, 96, 64)];
        root.color = [NSColor whiteColor];
        root.wantsLayer = YES;
        window.contentView = root;
        CountingView *child = [[CountingView alloc] initWithFrame:NSMakeRect(8, 8, 20, 20)];
        child.color = [NSColor redColor];
        [root addSubview:child];
        [window orderFront:nil];
        pump(window);

        assert(child.draws > 0);
        assert(windowPixel(window, 18, 46) == 0xff0000);
        unsigned childDraws = child.draws, rootDraws = root.draws;

        child.frameOrigin = NSMakePoint(60, 30);
        pump(window);

        fprintf(stderr, "child draws %u -> %u, root draws %u -> %u\n", childDraws, child.draws, rootDraws, root.draws);
        assert(windowPixel(window, 70, 24) == 0xff0000);
        assert(windowPixel(window, 18, 46) == 0xffffff);
        assert(child.draws == childDraws);
        assert(root.draws == rootDraws);

        // A move that clips the view draws it.
        child.frameOrigin = NSMakePoint(86, 30);
        pump(window);
        assert(windowPixel(window, 90, 24) == 0xff0000);

        printf("LAYER MOVE COMPOSES PASS\n");
    }
    return 0;
}
