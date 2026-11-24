#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>

@interface UpdatingView : NSView
@property NSUInteger draws;
@property NSUInteger updates;
@property BOOL manualDrawing;
@end
@implementation UpdatingView
- (BOOL)wantsUpdateLayer { return !self.manualDrawing; }
- (void)drawRect:(NSRect)dirty {
    self.draws++;
    [[NSColor redColor] setFill];
    NSRectFill(dirty);
}
- (void)updateLayer {
    self.updates++;
    self.layer.backgroundColor = [[NSColor greenColor] CGColor];
}
@end

@interface OverflowBlueView : NSView
@end
@implementation OverflowBlueView
- (void)drawRect:(NSRect)dirty {
    [[NSColor blueColor] setFill];
    NSRectFill(self.bounds);
}
@end

static void checkCase(BOOL zeroHeight, BOOL explicitLayer, BOOL updatingParent, BOOL alphaBeforeBacking) {
    unsigned char pixels[64 * 64 * 4];
    memset(pixels, 0, sizeof(pixels));
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CGContextRef cg = CGBitmapContextCreate(pixels, 64, 64, 8, 256, rgb,
            (CGBitmapInfo)(kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big));
    CGColorSpaceRelease(rgb);
    assert(cg);
    NSGraphicsContext *graphics = [NSGraphicsContext graphicsContextWithCGContext:cg flipped:NO];
    NSGraphicsContext *previous = [NSGraphicsContext currentContext];
    NSView *root = [[(updatingParent ? [UpdatingView class] : [NSView class]) alloc]
            initWithFrame:NSMakeRect(0, 0, 64, 64)];
    root.clipsToBounds = YES;
    UpdatingView *target = [[UpdatingView alloc] initWithFrame:NSMakeRect(8, 8, 32, zeroHeight ? 0 : 16)];
    if (alphaBeforeBacking)
        target.alphaValue = 0.5;
    if (explicitLayer)
        target.wantsLayer = YES;
    OverflowBlueView *overflow = [[OverflowBlueView alloc] initWithFrame:NSMakeRect(40, 32, 8, 8)];
    [target addSubview:overflow];
    [root addSubview:target];
    [root displayRectIgnoringOpacity:root.bounds inContext:graphics];
    assert([NSGraphicsContext currentContext] == previous);
    assert(target.wantsLayer == explicitLayer);
    assert(target.layer != nil);
    assert(target.draws == 0);
    assert(target.updates == 1);
    assert(target.layer.contents == nil);
    if (updatingParent) {
        assert(((UpdatingView *)root).draws == 0);
        assert(((UpdatingView *)root).updates == 1);
    }
    unsigned green = 0, blue = 0, red = 0;
    for (unsigned i = 0; i < 64 * 64; i++) {
        unsigned char *p = pixels + i * 4;
        green += p[0] == 0 && p[1] != 0 && p[2] == 0;
        blue += p[0] == 0 && p[1] == 0 && p[2] != 0;
        if (alphaBeforeBacking && (p[1] || p[2]))
            assert(p[3] >= 127 && p[3] <= 128);
        red += p[0] == 255 && p[1] == 0 && p[2] == 0 && p[3] == 255;
    }
    printf("UpdateLayerDisplay height=%d explicit=%d draws=%lu updates=%lu green=%u blue=%u red=%u\n",
            zeroHeight ? 0 : 16, explicitLayer, (unsigned long)target.draws,
            (unsigned long)target.updates, green, blue, red);
    assert(green == (updatingParent ? 4032 : (zeroHeight ? 0 : 512)));
    assert(blue == 64);
    assert(red == 0);
    target.alphaValue = 0.5;
    memset(pixels, 0, sizeof(pixels));
    [root displayRectIgnoringOpacity:root.bounds inContext:graphics];
    assert(target.draws == 0 && target.updates == 2);
    unsigned blueAlphaMin = 256, blueAlphaMax = 0, greenAlphaMin = 256, greenAlphaMax = 0;
    for (unsigned i = 0; i < 64 * 64; i++) {
        unsigned char *p = pixels + i * 4;
        if (p[2]) { blueAlphaMin = MIN(blueAlphaMin, p[3]); blueAlphaMax = MAX(blueAlphaMax, p[3]); }
        if (p[1]) { greenAlphaMin = MIN(greenAlphaMin, p[3]); greenAlphaMax = MAX(greenAlphaMax, p[3]); }
    }
    fprintf(stderr, "opacity blue=%u..%u green=%u..%u\n", blueAlphaMin, blueAlphaMax, greenAlphaMin, greenAlphaMax);
    if (!updatingParent)
        assert(blueAlphaMin >= 127 && blueAlphaMax <= 128);
    if (!zeroHeight) {
        if (!updatingParent)
            assert(greenAlphaMin >= 127 && greenAlphaMax <= 128);
    }
    if (!updatingParent) {
        target.layer.opacity = 0.25;
        memset(pixels, 0, sizeof(pixels));
        [root displayRectIgnoringOpacity:root.bounds inContext:graphics];
        assert(target.draws == 0 && target.updates == 3);
        for (unsigned i = 0; i < 64 * 64; i++) {
            unsigned char *p = pixels + i * 4;
            if (p[1] || p[2])
                assert(p[3] >= 63 && p[3] <= 64);
        }

        target.alphaValue = 0;
        target.layer.opacity = 0.25;
        memset(pixels, 0, sizeof(pixels));
        [root displayRectIgnoringOpacity:root.bounds inContext:graphics];

        unsigned ink = 0, alpha = 0;
        for (unsigned i = 0; i < 64 * 64; i++) {
            ink += pixels[i * 4 + 3] != 0;
            alpha = MAX(alpha, pixels[i * 4 + 3]);
        }
        fprintf(stderr, "zero-view-alpha custom-layer-opacity ink=%u alpha=%u updates=%lu\n",
                ink, alpha, (unsigned long)target.updates);
        assert(ink == (zeroHeight ? 64 : 576));
        assert(alpha >= 63 && alpha <= 64);
        assert(target.updates == 4);
    }
    CGContextRelease(cg);
}

static void checkLayeredChildTransition(void) {
    unsigned char pixels[64 * 64 * 4] = {0};
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CGContextRef cg = CGBitmapContextCreate(pixels, 64, 64, 8, 256, rgb,
            (CGBitmapInfo)(kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big));
    CGContextRef cache = CGBitmapContextCreate(NULL, 8, 8, 8, 32, rgb,
            (CGBitmapInfo)(kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big));
    CGColorSpaceRelease(rgb);
    CGContextSetRGBFillColor(cache, 0, 0, 1, 1);
    CGContextFillRect(cache, CGRectMake(0, 0, 8, 8));
    CGImageRef image = CGBitmapContextCreateImage(cache);
    NSGraphicsContext *graphics = [NSGraphicsContext graphicsContextWithCGContext:cg flipped:NO];
    NSView *root = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 64, 64)];
    UpdatingView *target = [[UpdatingView alloc] initWithFrame:NSMakeRect(8, 8, 32, 16)];
    target.manualDrawing = YES;
    target.wantsLayer = YES;
    OverflowBlueView *child = [[OverflowBlueView alloc] initWithFrame:NSMakeRect(40, 32, 8, 8)];
    child.wantsLayer = YES;
    child.alphaValue = 0.5;
    child.layer.contents = (id)image;
    [target addSubview:child];
    [root addSubview:target];
    target.manualDrawing = NO;
    [root displayRectIgnoringOpacity:root.bounds inContext:graphics];
    assert(target.draws == 0 && target.updates == 1);
    unsigned blue = 0;
    for (unsigned i = 0; i < 64 * 64; i++) {
        unsigned char *p = pixels + i * 4;
        if (p[2]) {
            blue++;
            assert(p[3] >= 127 && p[3] <= 128);
        }
    }
    assert(blue == 64);
    CGImageRelease(image);
    CGContextRelease(cache);
    CGContextRelease(cg);
    puts("UpdateLayerDisplay layered child transition PASS");
}

int main(void) {
    @autoreleasepool {
        for (NSUInteger zero = 0; zero < 2; zero++)
            for (NSUInteger explicitLayer = 0; explicitLayer < 2; explicitLayer++)
                checkCase(zero, explicitLayer, NO, NO);
        for (NSUInteger zero = 0; zero < 2; zero++)
            for (NSUInteger explicitLayer = 0; explicitLayer < 2; explicitLayer++)
                checkCase(zero, explicitLayer, NO, YES);
        checkCase(NO, NO, YES, NO);
        checkLayeredChildTransition();
    }
    puts("UpdateLayerDisplay PASS");
    return 0;
}
