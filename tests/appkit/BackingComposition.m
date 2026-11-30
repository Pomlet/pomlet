#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>
#import <objc/runtime.h>

@interface PaintView : NSView
@property BOOL testFlipped;
@property BOOL childPaint;
@property NSUInteger draws;
@property NSRect lastDamage;
@end
@implementation PaintView
- (BOOL)isFlipped { return self.testFlipped; }
- (BOOL)isOpaque { return !self.childPaint; }
- (void)drawRect:(NSRect)rect {
    self.draws++;
    self.lastDamage = rect;
    CGContextRef port = [NSGraphicsContext currentContext].CGContext;
    CGContextSetRGBFillColor(port, self.childPaint ? 1 : 0, 0, self.childPaint ? 0 : 1,
            self.childPaint ? 0.5 : 1);
    CGContextFillRect(port, self.bounds);
    CGContextSetRGBFillColor(port, 0, 1, 0, 1);
    CGContextFillRect(port, CGRectMake(NSMinX(self.bounds), NSMinY(self.bounds),
            NSWidth(self.bounds) / 4, NSHeight(self.bounds) / 4));
}
@end

@interface UpdatingGroup : NSView
@property NSUInteger updates;
@end
@implementation UpdatingGroup
- (BOOL)wantsUpdateLayer { return YES; }
- (void)updateLayer {
    self.updates++;
    self.layer.backgroundColor = [NSColor greenColor].CGColor;
}
@end

@interface InvalidatingView : PaintView
@property BOOL invalidatesDuringDraw;
@end
@implementation InvalidatingView
- (void)drawRect:(NSRect)rect {
    [super drawRect:rect];
    if (self.invalidatesDuringDraw) {
        self.invalidatesDuringDraw = NO;
        [self setNeedsDisplay:YES];
    }
}
@end

static CGImageRef completedImage;
@interface SnapshotGroup : NSView
@end
@implementation SnapshotGroup
- (CGImageRef)_darlingRenderedSubtreeImage { return completedImage; }
- (NSRect)_darlingRenderedSubtreeBounds { return self.bounds; }
@end

static void capture(NSWindow *window, unsigned char *pixels) {
    CGImageRef image = CGBitmapContextCreateImage(window.graphicsContext.CGContext);
    assert(image);
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef bitmap = CGBitmapContextCreate(pixels, 32, 32, 8, 128, space,
            kCGImageAlphaPremultipliedLast);
    assert(bitmap);
    CGContextDrawImage(bitmap, CGRectMake(0, 0, 32, 32), image);
    CGContextRelease(bitmap);
    CGColorSpaceRelease(space);
    CGImageRelease(image);
}

static void checkGeometry(BOOL rootFlipped, BOOL childFlipped, BOOL scaled, BOOL rootLayer) {
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 32, 32)
            styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed = NO;
    PaintView *root = [[PaintView alloc] initWithFrame:NSMakeRect(0, 0, 32, 32)];
    root.testFlipped = rootFlipped;
    root.clipsToBounds = YES;
    PaintView *child = [[PaintView alloc] initWithFrame:NSMakeRect(8, 6, 16, 12)];
    child.childPaint = YES;
    child.testFlipped = childFlipped;
    child.clipsToBounds = YES;
    if (scaled)
        child.bounds = NSMakeRect(20, 30, 8, 6);
    [root addSubview:child];
    window.contentView = root;
    [root displayRectIgnoringOpacity:root.bounds];
    unsigned char expected[32 * 32 * 4] = {0};
    capture(window, expected);

    child.wantsLayer = YES;
    if (rootLayer)
        root.wantsLayer = YES;
    [root displayRectIgnoringOpacity:root.bounds];
    unsigned char actual[32 * 32 * 4] = {0};
    capture(window, actual);
    unsigned mismatch = 0;
    for (unsigned i = 0; i < sizeof(actual); i++) {
        if (abs((int)expected[i] - actual[i]) > 1) {
            if (mismatch++ < 3)
                fprintf(stderr, "MISMATCH pixel=%u,%u channel=%u expected=%u actual=%u\n",
                        (i / 4) % 32, (i / 4) / 32, i % 4, expected[i], actual[i]);
        }
    }
    fprintf(stderr, "GEOMETRY rootFlip=%d childFlip=%d scaled=%d rootLayer=%d mismatches=%u\n",
            rootFlipped, childFlipped, scaled, rootLayer, mismatch);
    assert(mismatch == 0);
    [window setContentSize:NSMakeSize(40, 36)];
    [root displayRectIgnoringOpacity:root.bounds];
    [window setContentSize:NSMakeSize(32, 32)];
    [root displayRectIgnoringOpacity:root.bounds];
    memset(actual, 0, sizeof(actual));
    capture(window, actual);
    for (unsigned i = 0; i < sizeof(actual); i++)
        assert(abs((int)expected[i] - actual[i]) <= 1);
    if (rootLayer) {
        NSRect local = NSMakeRect(NSMinX(child.bounds) + 2, NSMinY(child.bounds) + 2, 2, 2);
        NSRect damage = [child convertRect:local toView:root];
        [child displayRectIgnoringOpacity:local];
        fprintf(stderr, "DAMAGE actual=%g,%g,%g,%g expected=%g,%g,%g,%g\n",
                root.lastDamage.origin.x, root.lastDamage.origin.y,
                root.lastDamage.size.width, root.lastDamage.size.height,
                damage.origin.x, damage.origin.y, damage.size.width, damage.size.height);
        assert(NSEqualRects(root.lastDamage, damage));
        memset(actual, 0, sizeof(actual));
        capture(window, actual);
        for (unsigned i = 0; i < sizeof(actual); i++)
            assert(abs((int)expected[i] - actual[i]) <= 1);
    }
    [window release];
    [child release];
    [root release];
}

static void checkPixel(const unsigned char *pixels, unsigned x, unsigned y,
        unsigned red, unsigned green, unsigned blue) {
    const unsigned char *p = pixels + (y * 32 + x) * 4;
    fprintf(stderr, "GROUP pixel=%u,%u rgba=%u,%u,%u,%u expected=%u,%u,%u,255\n",
            x, y, p[0], p[1], p[2], p[3], red, green, blue);
    assert(abs((int)p[0] - (int)red) <= 1);
    assert(abs((int)p[1] - (int)green) <= 1);
    assert(abs((int)p[2] - (int)blue) <= 1);
    assert(p[3] == 255);
}

static void checkGroup(void) {
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 32, 32)
            styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed = NO;
    PaintView *root = [[PaintView alloc] initWithFrame:NSMakeRect(0, 0, 32, 32)];
    UpdatingGroup *group = [[UpdatingGroup alloc] initWithFrame:NSMakeRect(8, 8, 16, 16)];
    group.alphaValue = 0.5;
    [root addSubview:group];
    window.contentView = root;
    [root displayRectIgnoringOpacity:root.bounds];

    // Add after the first update: backing descendants must join an existing
    // updateLayer group without changing the public wantsLayer preference.
    InvalidatingView *child = [[InvalidatingView alloc] initWithFrame:NSMakeRect(0, 0, 8, 8)];
    child.childPaint = YES;
    [group addSubview:child];
    assert(child.layer != nil && !child.wantsLayer);
    CALayer *custom = [CALayer layer];
    custom.anchorPoint = CGPointZero;
    custom.position = CGPointMake(4, 4);
    custom.bounds = CGRectMake(0, 0, 8, 8);
    custom.backgroundColor = [NSColor whiteColor].CGColor;
    [group.layer addSublayer:custom];
    [root displayRectIgnoringOpacity:root.bounds];
    assert(group.updates == 2 && child.draws == 1);
    unsigned char pixels[32 * 32 * 4] = {0};
    capture(window, pixels);
    // Bitmap rows run downward. Custom layers and view children share one
    // group opacity; overlap must not multiply the background alpha twice.
    checkPixel(pixels, 22, 10, 0, 128, 127);
    checkPixel(pixels, 14, 18, 128, 128, 255);
    checkPixel(pixels, 10, 18, 64, 64, 127);

    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.15]];
    assert(group.updates == 2); // Cache publication must not cause a paint loop.
    child.invalidatesDuringDraw = YES;
    [root displayRectIgnoringOpacity:root.bounds];
    assert(child.needsDisplay);
    [root displayRectIgnoringOpacity:root.bounds];
    assert(!child.needsDisplay);
    assert(group.updates == 4 && child.draws == 3);
    [window release];
    [child release];
    [group release];
    [root release];
    puts("PASS backing group opacity, custom sublayers, late children and callback damage");
}

static void checkCompletedSubtree(void) {
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef bitmap = CGBitmapContextCreate(NULL, 16, 16, 8, 64, space,
            kCGImageAlphaPremultipliedLast);
    CGContextSetRGBFillColor(bitmap, 0, 1, 0, 1);
    CGContextFillRect(bitmap, CGRectMake(0, 0, 16, 16));
    completedImage = CGBitmapContextCreateImage(bitmap);
    CGContextRelease(bitmap);
    CGColorSpaceRelease(space);

    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 32, 32)
            styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed = NO;
    PaintView *root = [[PaintView alloc] initWithFrame:NSMakeRect(0, 0, 32, 32)];
    SnapshotGroup *group = [[SnapshotGroup alloc] initWithFrame:NSMakeRect(8, 8, 16, 16)];
    PaintView *child = [[PaintView alloc] initWithFrame:NSMakeRect(0, 0, 16, 16)];
    child.childPaint = YES;
    child.wantsLayer = YES;
    [group addSubview:child];
    [root addSubview:group];
    window.contentView = root;
    root.wantsLayer = YES;
    [root displayRectIgnoringOpacity:root.bounds];
    unsigned char pixels[32 * 32 * 4] = {0};
    capture(window, pixels);
    checkPixel(pixels, 16, 16, 0, 255, 0);
    assert(child.draws == 0 && child.layer.superlayer == nil);
    [window release];
    [child release];
    [group release];
    [root release];
    CGImageRelease(completedImage);
    completedImage = NULL;
    puts("PASS completed subtrees are composed once");
}

static id layerContext(NSView *view) {
    Ivar ivar = class_getInstanceVariable([NSView class], "_layerContext");
    assert(ivar);
    return object_getIvar(view, ivar);
}

@interface NSObject (ContextMode)
- (BOOL)isSoftware;
@end

static void checkHostedBoundary(void) {
    // A layer tree gets its context in a window.
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 16, 16)
            styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed = NO;
    NSView *host = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 16, 16)];
    window.contentView = host;
    host.wantsLayer = YES;
    assert([layerContext(host) isSoftware]);
    CALayer *hosted = [CALayer layer];
    hosted.affineTransform = CGAffineTransformMakeTranslation(3, 4);
    host.layer = hosted;
    assert(![layerContext(host) isSoftware]);
    assert(host.layer.affineTransform.tx == 3 && host.layer.affineTransform.ty == 4);
    NSView *ordinary = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 8, 8)];
    [host addSubview:ordinary];
    assert(ordinary.layer.superlayer == hosted && layerContext(ordinary) == nil);
    UpdatingGroup *updating = [[UpdatingGroup alloc] initWithFrame:NSMakeRect(0, 0, 8, 8)];
    [host addSubview:updating];
    // The GL renderer of a hosted tree draws all of it (see layerTreeIsSoftware() in NSView.m).
    assert(updating.layer.superlayer == hosted && layerContext(updating) == nil);
    [updating release];
    [ordinary release];
    [window release];
    [host release];
    puts("PASS hosted native layers keep their subviews in one tree");
}

static void checkMovingRoot(BOOL layered) {
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 32, 32)
            styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed = NO;
    PaintView *root = [[PaintView alloc] initWithFrame:NSMakeRect(0, 0, 32, 32)];
    root.clipsToBounds = YES;
    PaintView *child = [[PaintView alloc] initWithFrame:NSMakeRect(8, 8, 8, 8)];
    child.childPaint = YES;
    child.clipsToBounds = YES;
    child.wantsLayer = layered;
    [root addSubview:child];
    window.contentView = root;
    [root displayRectIgnoringOpacity:root.bounds];
    child.frame = NSMakeRect(20, 8, 8, 8);
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.12]];
    [root displayIfNeeded];
    unsigned char pixels[32 * 32 * 4] = {0};
    capture(window, pixels);
    checkPixel(pixels, 12, 20, 0, 0, 255);
    checkPixel(pixels, 24, 20, 128, 0, 127);
    [child setFrameSize:NSMakeSize(4, 8)];
    [root displayIfNeeded];
    capture(window, pixels);
    checkPixel(pixels, 26, 20, 0, 0, 255);
    checkPixel(pixels, 22, 20, 128, 0, 127);
    [child setFrameSize:NSMakeSize(12, 8)];
    [root displayIfNeeded];
    capture(window, pixels);
    checkPixel(pixels, 30, 20, 128, 0, 127);
    [window release];
    [child release];
    [root release];
    printf("PASS moving and resizing views repaint old and new coverage (layered=%d)\n", layered);
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    [NSApplication sharedApplication];
    for (unsigned rootFlip = 0; rootFlip < 2; rootFlip++)
        for (unsigned childFlip = 0; childFlip < 2; childFlip++)
            for (unsigned scaled = 0; scaled < 2; scaled++)
                for (unsigned rootLayer = 0; rootLayer < 2; rootLayer++)
                    checkGeometry(rootFlip, childFlip, scaled, rootLayer);
    checkGroup();
    checkCompletedSubtree();
    checkHostedBoundary();
    checkMovingRoot(NO);
    checkMovingRoot(YES);
    [pool drain];
    puts("PASS backing composition geometry");
}
