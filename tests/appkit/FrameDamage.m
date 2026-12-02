#import <AppKit/AppKit.h>
#import <CoreGraphics/CoreGraphics.h>
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

@interface DamageRoot : NSView {
    NSRect _damage;
    unsigned _damageCalls;
}
- (void)resetDamage;
- (NSRect)damage;
- (unsigned)damageCalls;
@end
@implementation DamageRoot
- (BOOL)isOpaque { return YES; }
- (void)setNeedsDisplayInRect:(NSRect)rect {
    _damage = _damageCalls ? NSUnionRect(_damage, rect) : rect;
    _damageCalls++;
    [super setNeedsDisplayInRect:rect];
}
- (void)resetDamage { _damage = NSZeroRect; _damageCalls = 0; }
- (NSRect)damage { return _damage; }
- (unsigned)damageCalls { return _damageCalls; }
- (void)drawRect:(NSRect)rect {
    CGContextRef context = [[NSGraphicsContext currentContext] CGContext];
    CGContextSetRGBFillColor(context, 1, 1, 1, 1);
    CGContextFillRect(context, [self bounds]);
}
@end

// Real raster snapshots using the locally supported rendered-subtree hooks.
// Native Cocoa does not implement these private hooks.
@interface FrameSurface : NSView {
    CGImageRef _image;
}
- (CGImageRef)_darlingRenderedSubtreeImage;
- (NSRect)_darlingRenderedSubtreeBounds;
@end
@implementation FrameSurface
- (NSRect)_darlingRenderedSubtreeBounds { return NSInsetRect([self bounds], -2, -2); }
- (CGImageRef)_darlingRenderedSubtreeImage {
    NSRect paint = [self _darlingRenderedSubtreeBounds];
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(NULL, paint.size.width, paint.size.height,
            8, 0, rgb, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(rgb);
    assert(context);
    CGContextTranslateCTM(context, -paint.origin.x, -paint.origin.y);
    CGContextSetRGBFillColor(context, 0, 0, 1, 1);
    CGContextFillRect(context, paint);
    CGContextSetRGBFillColor(context, 1, 0, 0, 1);
    CGContextFillRect(context, [[[self subviews] objectAtIndex:0] frame]);
    CGImageRef image = CGBitmapContextCreateImage(context);
    CGContextRelease(context);
    assert(image);
    CGImageRelease(_image);
    _image = image;
    return image;
}
- (void)dealloc { CGImageRelease(_image); [super dealloc]; }
@end

static void clearDamage(NSView *view) {
    [view setNeedsDisplay:NO];
    for (NSView *child in [view subviews])
        clearDamage(child);
}

static void assertClean(DamageRoot *root, NSView *group, NSView *child, const char *name) {
    fprintf(stderr, "FRAME DAMAGE %s root=%d group=%d child=%d invalidations=%u\n",
            name, [root needsDisplay], [group needsDisplay], [child needsDisplay], [root damageCalls]);
    assert(![root needsDisplay] && ![group needsDisplay] && ![child needsDisplay]);
    assert([root damageCalls] == 0);
}

static void draw(DamageRoot *root, NSRect rect, unsigned char *pixels) {
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixels, 64, 40, 8, 64 * 4, rgb,
            (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(rgb);
    assert(context);
    NSGraphicsContext *graphics = [NSGraphicsContext graphicsContextWithCGContext:context flipped:NO];
    assert(graphics);
    [root displayRectIgnoringOpacity:rect inContext:graphics];
    CGContextRelease(context);
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    BOOL ordinary = getenv("POMLET_FRAME_NATIVE_CONTROL") != NULL;
    DamageRoot *root = [[DamageRoot alloc] initWithFrame:NSMakeRect(0, 0, 64, 40)];
    NSView *group = ordinary ? [[NSView alloc] initWithFrame:NSMakeRect(10, 10, 20, 14)]
            : [[FrameSurface alloc] initWithFrame:NSMakeRect(10, 10, 20, 14)];
    [group setAutoresizesSubviews:NO];
    NSView *child = [[NSView alloc] initWithFrame:NSMakeRect(2, 3, 6, 4)];
    [group addSubview:child];
    [root addSubview:group];
    clearDamage(root);
    [root resetDamage];
    [child setFrame:[child frame]];
    assertClean(root, group, child, "unchanged-frame");
    [child setFrameOrigin:[child frame].origin];
    assertClean(root, group, child, "unchanged-origin");
    [child setFrameSize:[child frame].size];
    assertClean(root, group, child, "unchanged-size");
    [group setFrame:[group frame]];
    assertClean(root, group, child, "unchanged-rendered-group");

    if (!ordinary) {
        unsigned char pixels[64 * 40 * 4] = {0}, expected[sizeof(pixels)] = {0};
        draw(root, [root bounds], pixels);
        for (unsigned operation = 0; operation < 2; operation++) {
            clearDamage(root);
            [root resetDamage];
            NSRect oldPaint = [group convertRect:[(FrameSurface *)group _darlingRenderedSubtreeBounds] toView:root];
            if (operation == 0)
                [child setFrameOrigin:NSMakePoint(10, 3)];
            else
                [child setFrameSize:NSMakeSize(8, 6)];
            assert([group needsDisplay] && [root needsDisplay] && [root damageCalls] > 0);
            assert(NSContainsRect([root damage], oldPaint));
            draw(root, [root damage], pixels);
            memset(expected, 0, sizeof(expected));
            draw(root, [root bounds], expected);
            assert(memcmp(pixels, expected, sizeof(pixels)) == 0);
            unsigned oldRed = 0, oldBlue = 0, currentRed = 0;
            for (unsigned y = 0; y < 40; y++) {
                const unsigned char *old = pixels + (y * 64 + 13) * 4;
                const unsigned char *current = pixels + (y * 64 + 21) * 4;
                oldRed += old[0] == 255 && old[1] == 0 && old[2] == 0 && old[3] == 255;
                oldBlue += old[0] == 0 && old[1] == 0 && old[2] == 255 && old[3] == 255;
                currentRed += current[0] == 255 && current[1] == 0 && current[2] == 0 && current[3] == 255;
            }
            assert(oldRed == 0 && oldBlue > 0 && currentRed == (operation == 0 ? 4 : 6));
        }
    }
    [child release];
    [group release];
    [root release];
    [pool drain];
    fprintf(stderr, "FRAME DAMAGE PASS %s\n", ordinary ? "native ordinary unchanged geometry" : "no-op/real move+resize/incremental pixels");
    return 0;
}
