// Item views in a scroll view's layer-backed document, reused by their container's -layout as in a gallery: two
// sets at the same frames, one hidden and one shown, each holding an NSImageView placed by constraints. A slot
// whose new item has no image shows the scroll view's background.
#import <AppKit/AppKit.h>
#include <stdio.h>
#include "X11WindowPixels.h"

static int failures;

static NSImage *solidImage(NSColor *color) {
    NSImage *image = [[[NSImage alloc] initWithSize:NSMakeSize(32, 32)] autorelease];
    [image lockFocus];
    [color setFill];
    NSRectFill(NSMakeRect(0, 0, 32, 32));
    [image unlockFocus];
    return image;
}

@interface ItemView : NSView
@property(retain) NSImageView *imageView;
@end

@implementation ItemView
- (instancetype)initWithFrame:(NSRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.wantsLayer = YES;
        self.imageView = [[[NSImageView alloc] initWithFrame:NSZeroRect] autorelease];
        self.imageView.translatesAutoresizingMaskIntoConstraints = NO;
        self.imageView.imageScaling = NSImageScaleAxesIndependently;
        [self addSubview:self.imageView];
        [NSLayoutConstraint activateConstraints:@[
            [self.imageView.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:4],
            [self.imageView.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-4],
            [self.imageView.topAnchor constraintEqualToAnchor:self.topAnchor constant:4],
            [self.imageView.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-4],
        ]];
    }
    return self;
}
@end

@interface FlippedView : NSView
@end

@implementation FlippedView
- (BOOL)isFlipped {
    return YES;
}
@end

@interface ReusingView : FlippedView
@property(retain) NSArray *shown;
@property(retain) NSArray *sets;
@property int current;
@end

@implementation ReusingView
- (void)layout {
    [super layout];
    NSArray *old = self.sets[self.current];
    self.current ^= 1;
    NSArray *items = self.sets[self.current];
    for (NSUInteger slot = 0; slot < items.count; slot++) {
        ItemView *item = items[slot];
        [old[slot] setHidden:YES];
        item.frame = NSMakeRect(10 + 50 * slot, 10, 40, 40);
        id image = self.shown[slot];
        item.imageView.image = image == [NSNull null] ? nil : image;
        item.hidden = NO;
    }
}
@end

static void pump(NSWindow *window) {
    for (int i = 0; i < 10; i++) {
        [window displayIfNeeded];
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
    }
}

static void check(NSWindow *window, const char *step, uint32_t first, uint32_t second) {
    static uint32_t pixels[160 * 80];
    X11WindowReadRGB(window, 160, 80, pixels);
    uint32_t a = pixels[30 * 160 + 30], b = pixels[30 * 160 + 80];
    if (a != first || b != second) {
        printf("FAIL %s: slots show %06x %06x, expected %06x %06x\n", step, a, b, first, second);
        failures++;
    }
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 160, 80)
                                                       styleMask:NSWindowStyleMaskBorderless
                                                         backing:NSBackingStoreBuffered
                                                           defer:NO];
        window.releasedWhenClosed = NO;
        NSView *root = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 160, 80)] autorelease];
        root.wantsLayer = YES;
        window.contentView = root;
        NSScrollView *scroll = [[[NSScrollView alloc] initWithFrame:root.bounds] autorelease];
        scroll.backgroundColor = [NSColor colorWithDeviceRed:0.5 green:0.5 blue:0.5 alpha:1];
        scroll.drawsBackground = YES;
        [root addSubview:scroll];
        FlippedView *document = [[[FlippedView alloc] initWithFrame:NSMakeRect(0, 0, 160, 200)] autorelease];
        scroll.documentView = document;
        NSView *layered = [[[NSView alloc] initWithFrame:document.bounds] autorelease];
        layered.wantsLayer = YES;
        [document addSubview:layered];
        ReusingView *container = [[[ReusingView alloc] initWithFrame:layered.bounds] autorelease];
        [layered addSubview:container];
        NSMutableArray *sets = [NSMutableArray array];
        for (int set = 0; set < 2; set++) {
            NSMutableArray *items = [NSMutableArray array];
            for (int slot = 0; slot < 2; slot++) {
                ItemView *item = [[[ItemView alloc] initWithFrame:NSMakeRect(10 + 50 * slot, 10, 40, 40)] autorelease];
                item.hidden = YES;
                [container addSubview:item];
                [items addObject:item];
            }
            [sets addObject:items];
        }
        container.sets = sets;
        container.current = 1;

        NSImage *red = solidImage([NSColor colorWithDeviceRed:1 green:0 blue:0 alpha:1]);
        NSImage *blue = solidImage([NSColor colorWithDeviceRed:0 green:0 blue:1 alpha:1]);
        id none = [NSNull null];
        NSArray *contents[] = { @[ red, blue ], @[ none, red ], @[ blue, none ], @[ none, none ], @[ red, blue ] };
        uint32_t expected[][2] = { { 0xff0000, 0x0000ff }, { 0x808080, 0xff0000 }, { 0x0000ff, 0x808080 },
                                   { 0x808080, 0x808080 }, { 0xff0000, 0x0000ff } };
        [window orderFront:nil];
        for (int round = 0; round < 5; round++) {
            container.shown = contents[round];
            container.needsLayout = YES;
            pump(window);
            char step[32];
            snprintf(step, sizeof step, "round %d", round);
            check(window, step, expected[round][0], expected[round][1]);
        }
    }
    if (failures == 0)
        printf("LAYER REUSE SCROLL COMPOSES PASS\n");
    return failures != 0;
}
