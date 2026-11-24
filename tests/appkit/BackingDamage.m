#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#include <assert.h>

static CGPathRef clippingPath;

// Exercise backing pixels without creating a native surface or visible window.
@interface BackingView : NSView
@property BOOL leavesTransparent;
@property BOOL usesClip;
@property NSRect lastDamage;
@end
@implementation BackingView
- (BOOL)canDraw { return YES; }

- (void)_createLayerContextIfNeeded {}

- (CGPathRef)_darlingClippingPath { return self.usesClip ? clippingPath : NULL; }

- (BOOL)_darlingClippingEvenOdd { return NO; }

- (void)drawRect:(NSRect)rect {
    self.lastDamage = rect;
    if (self.leavesTransparent)
        return;

    [[NSColor greenColor] set];
    NSRectFill(rect);
}
@end

@interface CustomFocusView : BackingView
@property(retain) NSGraphicsContext *drawingContext;
@end
@implementation CustomFocusView
- (void)lockFocus {
    [self lockFocusIfCanDrawInContext:self.drawingContext];
}

- (void)dealloc {
    [_drawingContext release];
    [super dealloc];
}
@end

static void pixel(CGImageRef image, NSUInteger x, NSUInteger y,
                  unsigned char red, unsigned char green, unsigned char blue,
                  unsigned char alpha) {
    CFDataRef data = CGDataProviderCopyData(CGImageGetDataProvider(image));
    const unsigned char *p = CFDataGetBytePtr(data) + y * CGImageGetBytesPerRow(image) + x * 4;
    fprintf(stderr, "pixel %lu,%lu = %u %u %u %u\n", (unsigned long)x, (unsigned long)y,
            p[2], p[1], p[0], p[3]);
    assert(p[2] == red && p[1] == green && p[0] == blue && p[3] == alpha);
    CFRelease(data);
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    BackingView *view = [[BackingView alloc] initWithFrame:NSMakeRect(0, 0, 16, 8)];
    view.wantsLayer = YES;
    [view lockFocus];
    [[NSColor redColor] set];
    NSRectFill(view.bounds);
    [view unlockFocus];
    CGImageRef first = CGImageRetain((CGImageRef)view.layer.contents);
    pixel(first, 12, 4, 255, 0, 0, 255);

    [view lockFocus];
    [[NSColor blueColor] set];
    NSRectFill(NSMakeRect(0, 0, 4, 8));
    [view unlockFocus];
    pixel((CGImageRef)view.layer.contents, 2, 4, 0, 0, 255, 255);
    pixel((CGImageRef)view.layer.contents, 12, 4, 255, 0, 0, 255);
    pixel(first, 2, 4, 255, 0, 0, 255); // Published images remain immutable.

    [view lockFocus];
    CGContextClearRect([NSGraphicsContext currentContext].CGContext, CGRectMake(0, 0, 4, 8));
    [view unlockFocus];
    pixel((CGImageRef)view.layer.contents, 2, 4, 0, 0, 0, 0);
    pixel((CGImageRef)view.layer.contents, 12, 4, 255, 0, 0, 255);
    [view displayRectIgnoringOpacity:NSMakeRect(0, 0, 4, 8)];
    pixel((CGImageRef)view.layer.contents, 2, 4, 0, 255, 0, 255);
    pixel((CGImageRef)view.layer.contents, 12, 4, 255, 0, 0, 255);
    view.leavesTransparent = YES;
    [view displayRectIgnoringOpacity:NSMakeRect(0, 0, 4, 8)];
    pixel((CGImageRef)view.layer.contents, 2, 4, 0, 0, 0, 0);
    pixel((CGImageRef)view.layer.contents, 12, 4, 255, 0, 0, 255);

    view.leavesTransparent = NO;
    clippingPath = CGPathCreateWithRect(CGRectMake(0, 0, 8, 8), NULL);
    view.usesClip = YES;
    [view displayRectIgnoringOpacity:view.bounds];
    pixel((CGImageRef)view.layer.contents, 2, 4, 0, 255, 0, 255);
    pixel((CGImageRef)view.layer.contents, 12, 4, 0, 0, 0, 0);
    view.usesClip = NO;
    CGPathRelease(clippingPath);
    clippingPath = NULL;

    view.frame = NSMakeRect(0, 0, 24, 8);
    [view displayRectIgnoringOpacity:NSMakeRect(0, 0, 4, 8)];
    assert(NSEqualRects(view.lastDamage, view.bounds));
    assert(CGImageGetWidth((CGImageRef)view.layer.contents) == 24);
    pixel((CGImageRef)view.layer.contents, 2, 4, 0, 255, 0, 255);
    pixel((CGImageRef)view.layer.contents, 20, 4, 0, 255, 0, 255);
    view.wantsLayer = NO;
    view.wantsLayer = YES;
    [view displayRectIgnoringOpacity:NSMakeRect(0, 0, 4, 8)];
    pixel((CGImageRef)view.layer.contents, 20, 4, 0, 255, 0, 255);
    CGImageRelease(first);
    [view release];
    CustomFocusView *custom = [[CustomFocusView alloc] initWithFrame:NSMakeRect(0, 0, 16, 8)];
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef bitmap = CGBitmapContextCreate(NULL, 16, 8, 8, 0, space,
            kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Host);
    custom.drawingContext = [NSGraphicsContext graphicsContextWithCGContext:bitmap flipped:NO];
    custom.wantsLayer = YES;
    NSRect damage = NSMakeRect(0, 0, 4, 8);
    [custom displayRectIgnoringOpacity:damage];
    assert(NSEqualRects(custom.lastDamage, damage));
    [custom release];
    CGContextRelease(bitmap);
    CGColorSpaceRelease(space);
    [pool drain];
    fputs("BACKING DAMAGE PASS\n", stderr);
    return 0;
}
