// Layer-backed item views that a container reuses in its -layout, hiding one set and showing another at the same
// frames with other contents, show their new contents: a slot whose new item draws nothing shows what is under it.
#import <AppKit/AppKit.h>
#include <stdio.h>
#include "X11WindowPixels.h"

static int failures;

@interface FillView : NSView
@property(copy) NSColor *color;
@property BOOL direct;
@end

static BOOL directContents;

static CGImageRef solidImage(NSColor *color) {
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(NULL, 8, 8, 8, 32, space, kCGImageAlphaPremultipliedFirst);
    CGContextSetRGBFillColor(context, color.redComponent, color.greenComponent, color.blueComponent, 1);
    CGContextFillRect(context, CGRectMake(0, 0, 8, 8));
    CGImageRef image = CGBitmapContextCreateImage(context);
    CGContextRelease(context);
    CGColorSpaceRelease(space);
    return (CGImageRef) [(id) image autorelease];
}

@implementation FillView
// In direct mode the view shows its colour as layer contents, as image views that hand their image to the layer do.
- (void)show {
    if (!self.direct)
        [self setNeedsDisplay:YES];
    else
        self.layer.contents = self.color == nil ? nil : (id) solidImage(self.color);
}

- (BOOL)isOpaque {
    if (self.direct)
        return NO;
    return self.color != nil && self.color.alphaComponent == 1;
}

- (void)drawRect:(NSRect)dirty {
    if (self.color == nil)
        return;
    [self.color setFill];
    NSRectFill(self.bounds);
}
@end

@interface ItemView : NSView
@property(retain) FillView *image;
@end

@implementation ItemView
- (instancetype)initWithFrame:(NSRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.wantsLayer = YES;
        self.image = [[[FillView alloc] initWithFrame:NSMakeRect(4, 4, 32, 32)] autorelease];
        if (directContents) {
            self.image.direct = YES;
            self.image.wantsLayer = YES;
        }
        [self addSubview:self.image];
    }
    return self;
}
@end

// Shows the colours of `shown` in its slots, from one of two sets of item views.
@interface ReusingView : NSView
@property(retain) NSArray *shown;
@property(retain) NSArray *sets;
@property int current;
@property BOOL inViewWillDraw;
@end

@implementation ReusingView
- (void)reuse {
    NSArray *old = self.sets[self.current];
    self.current ^= 1;
    NSArray *items = self.sets[self.current];
    for (NSUInteger slot = 0; slot < items.count; slot++) {
        ItemView *item = items[slot];
        [old[slot] setHidden:YES];
        item.frame = NSMakeRect(10 + 50 * slot, 10, 40, 40);
        NSColor *color = self.shown[slot] == [NSNull null] ? nil : self.shown[slot];
        if (![item.image.color isEqual:color]) {
            item.image.color = color;
            [item.image show];
        }
        item.hidden = NO;
    }
}

- (void)layout {
    [super layout];
    if (!self.inViewWillDraw)
        [self reuse];
}

- (void)viewWillDraw {
    if (self.inViewWillDraw)
        [self reuse];
    [super viewWillDraw];
}
@end

static void pump(NSWindow *window) {
    for (int i = 0; i < 10; i++) {
        [window displayIfNeeded];
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
    }
}

static uint32_t windowPixel(NSWindow *window, unsigned x, unsigned y) {
    static uint32_t pixels[160 * 80];
    X11WindowReadRGB(window, 160, 80, pixels);
    return pixels[y * 160 + x];
}

// The slots' centres are 30 points from the bottom, 30 and 80 from the left.
static void check(NSWindow *window, const char *step, uint32_t first, uint32_t second) {
    uint32_t a = windowPixel(window, 30, 50), b = windowPixel(window, 80, 50);
    if (a != first || b != second) {
        printf("FAIL %s: slots show %06x %06x, expected %06x %06x\n", step, a, b, first, second);
        failures++;
    }
}

static void run(BOOL inViewWillDraw, BOOL direct) {
    directContents = direct;
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 160, 80)
                                                   styleMask:NSWindowStyleMaskBorderless
                                                     backing:NSBackingStoreBuffered
                                                       defer:NO];
    window.releasedWhenClosed = NO;
    NSView *root = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 160, 80)] autorelease];
    root.wantsLayer = YES;
    window.contentView = root;
    FillView *background = [[[FillView alloc] initWithFrame:root.bounds] autorelease];
    background.color = [NSColor colorWithDeviceRed:0.5 green:0.5 blue:0.5 alpha:1];
    [root addSubview:background];
    ReusingView *container = [[[ReusingView alloc] initWithFrame:background.bounds] autorelease];
    container.inViewWillDraw = inViewWillDraw;
    [background addSubview:container];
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

    NSColor *red = [NSColor colorWithDeviceRed:1 green:0 blue:0 alpha:1];
    NSColor *blue = [NSColor colorWithDeviceRed:0 green:0 blue:1 alpha:1];
    char mode[32];
    snprintf(mode, sizeof mode, "%s%s", inViewWillDraw ? "viewWillDraw" : "layout", direct ? " contents" : "");
    char step[64];

    container.shown = @[ red, blue ];
    container.needsLayout = YES;
    [container setNeedsDisplay:YES];
    [window orderFront:nil];
    pump(window);
    snprintf(step, sizeof step, "%s: first items", mode);
    check(window, step, 0xff0000, 0x0000ff);

    NSArray *contents[] = { @[ [NSNull null], red ], @[ blue, [NSNull null] ], @[ [NSNull null], [NSNull null] ],
                            @[ red, blue ] };
    uint32_t expected[][2] = { { 0x808080, 0xff0000 }, { 0x0000ff, 0x808080 }, { 0x808080, 0x808080 },
                               { 0xff0000, 0x0000ff } };
    for (int round = 0; round < 4; round++) {
        container.shown = contents[round];
        container.needsLayout = YES;
        [container setNeedsDisplay:YES];
        pump(window);
        snprintf(step, sizeof step, "%s: round %d", mode, round);
        check(window, step, expected[round][0], expected[round][1]);
    }
    [window close];
    [window release];
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        for (int direct = 0; direct < 2; direct++) {
            run(NO, direct);
            run(YES, direct);
        }
    }
    if (failures == 0)
        printf("LAYER REUSE COMPOSES PASS\n");
    return failures != 0;
}
