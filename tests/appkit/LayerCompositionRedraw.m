// A layer tree that changed by itself (a layer property, an animation frame) is composed again without drawing
// the views in it, whose drawing is in their layers; a view marked for display meanwhile is still drawn.
#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#include <stdio.h>

static unsigned checks;
static void check(BOOL value, const char *name) {
    if (!value) {
        fprintf(stderr, "FAIL %s\n", name);
        exit(1);
    }
    ++checks;
}

@interface CountingView : NSView
@property NSUInteger draws;
@end

@implementation CountingView
- (void)drawRect:(NSRect)dirtyRect {
    self.draws++;
    [[NSColor colorWithCalibratedRed:0.2 green:0.4 blue:0.6 alpha:1] set];
    NSRectFill(dirtyRect);
}
@end

static void pump(NSTimeInterval seconds) {
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]];
}

static void setOpacity(NSView *view, float opacity) {
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    view.layer.opacity = opacity;
    [CATransaction commit];
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 80, 40)
                                                       styleMask:NSWindowStyleMaskBorderless
                                                         backing:NSBackingStoreBuffered
                                                           defer:NO];
        CountingView *root = [[CountingView alloc] initWithFrame:NSMakeRect(0, 0, 80, 40)];
        CountingView *faded = [[CountingView alloc] initWithFrame:NSMakeRect(0, 0, 40, 40)];
        CountingView *other = [[CountingView alloc] initWithFrame:NSMakeRect(40, 0, 40, 40)];
        root.wantsLayer = YES;
        [root addSubview:faded];
        [root addSubview:other];
        window.contentView = root;
        [window orderFront:nil];
        [window display];
        pump(0.3);
        check(root.draws > 0 && faded.draws > 0 && other.draws > 0, "first display draws the views");

        NSUInteger rootDraws = root.draws, fadedDraws = faded.draws, otherDraws = other.draws;
        setOpacity(faded, 0.5);
        pump(0.3);
        check(root.draws == rootDraws, "composing doesn't draw the root");
        check(faded.draws == fadedDraws, "composing doesn't draw the changed layer's view");
        check(other.draws == otherDraws, "composing doesn't draw other views");

        [other setNeedsDisplay:YES];
        setOpacity(faded, 0.25);
        pump(0.3);
        check(other.draws > otherDraws, "a view marked for display is drawn");
        check(faded.draws == fadedDraws, "a view not marked isn't drawn");

        printf("PASS (%u checks)\n", checks);
    }
    return 0;
}
