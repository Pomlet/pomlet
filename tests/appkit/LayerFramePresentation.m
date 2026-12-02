#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#include <unistd.h>

static NSUInteger flushes;
static NSUInteger attachedFrames;
static void (*originalFlush)(id, SEL);
static void (*originalTimer)(id, SEL, NSTimer *);

static void observedFlush(id context, SEL selector) {
    flushes++;
    originalFlush(context, selector);
}

static void observedTimer(id context, SEL selector, NSTimer *timer) {
    // An attached root has a layer tree, which it draws into its window's surface or, in
    // software, into the window through its view's display
    if (object_getIvar(context, class_getInstanceVariable([context class], "_layer")) != nil)
        attachedFrames++;
    originalTimer(context, selector, timer);
}

static void Require(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "FRAME PRESENTATION FAIL %s\n", message);
        exit(21);
    }
}

static BOOL WaitFor(NSString *path, BOOL pump) {
    // The run loop may return early when nothing is due, so the deadline is wall-clock time.
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:30];
    while ([deadline timeIntervalSinceNow] > 0) {
        if ([[NSFileManager defaultManager] fileExistsAtPath:path])
            return YES;
        if (pump)
            [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
        else
            usleep(10000);
    }
    return NO;
}

@interface PaintView : NSView
@end
@implementation PaintView
- (void)drawRect:(NSRect)rect {
    fprintf(stderr, "FRAME DRAW screen=%d\n",
            [NSGraphicsContext currentContext].isDrawingToScreen);
    [[NSColor redColor] set];
    NSRectFill(NSMakeRect(0, 0, 16, 16));
    [[NSColor greenColor] set];
    NSRectFill(NSMakeRect(16, 0, 16, 16));
}
@end

static CGImageRef BlueImage(void) {
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef bitmap = CGBitmapContextCreate(NULL, 32, 16, 8, 128, space,
            kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
    CGContextSetRGBFillColor(bitmap, 0, 0, 1, 1);
    CGContextFillRect(bitmap, CGRectMake(0, 0, 32, 16));
    CGImageRef image = CGBitmapContextCreateImage(bitmap);
    CGContextRelease(bitmap);
    CGColorSpaceRelease(space);
    return image;
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    [NSApplication sharedApplication];
    Method flush = class_getInstanceMethod(NSClassFromString(@"CALayerContext"), @selector(flush));
    Require(flush != NULL, "owned context flush method exists");
    originalFlush = (void *)method_setImplementation(flush, (IMP)observedFlush);
    Method timer = class_getInstanceMethod(NSClassFromString(@"CALayerContext"), @selector(timer:));
    Require(timer != NULL, "owned timer frame method exists");
    originalTimer = (void *)method_setImplementation(timer, (IMP)observedTimer);

    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 32, 16)
            styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    window.title = @"pomlet-frame-presentation-fixture";
    window.releasedWhenClosed = NO;
    [window orderFront:nil];
    PaintView *view = [[PaintView alloc] initWithFrame:NSMakeRect(0, 0, 32, 16)];
    view.wantsLayer = YES;
    NSView *child = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 1, 1)];
    [view addSubview:child];
    window.contentView = view;

    NSUInteger beforeDisplay = flushes;
    [view display];
    fprintf(stderr, "FRAME DISPLAY flushes=%lu\n", (unsigned long)(flushes - beforeDisplay));
    Require(flushes - beforeDisplay == 1, "normal backed display presents once for root");
    fputs("FRAME DISPLAY READY\n", stderr);
    fflush(stderr);
    Require(WaitFor(@"/private/tmp/pomlet-frame-presentation-timer", NO), "display capture completed");

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    CGImageRef blue = BlueImage();
    view.layer.contents = (id)blue;
    CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"opacity"];
    animation.fromValue = @1;
    animation.toValue = @1;
    animation.duration = 10;
    animation.beginTime = CACurrentMediaTime();
    NSUInteger beforeTimer = flushes;
    NSUInteger beforeFrames = attachedFrames;
    [view.layer addAnimation:animation forKey:@"presentation-test"];
    [CATransaction commit];
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.15]];
    fprintf(stderr, "FRAME TIMER flushes=%lu frames=%lu\n",
            (unsigned long)(flushes - beforeTimer), (unsigned long)(attachedFrames - beforeFrames));
    fputs("FRAME TIMER READY\n", stderr);
    fflush(stderr);
    Require(WaitFor(@"/private/tmp/pomlet-frame-presentation-offscreen", YES), "timer capture completed");

    NSUInteger beforeOffscreen = flushes;
    uint8_t pixels[32 * 16 * 4] = {0};
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef bitmap = CGBitmapContextCreate(pixels, 32, 16, 8, 128, space,
            kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
    NSGraphicsContext *offscreen = [NSGraphicsContext graphicsContextWithGraphicsPort:bitmap flipped:NO];
    [view displayRectIgnoringOpacity:view.bounds inContext:offscreen];
    Require(flushes == beforeOffscreen, "offscreen display does not present layer frames");
    Require(view.layer.contents == (id)blue, "offscreen display preserves onscreen contents");
    size_t red = 0, green = 0;
    for (size_t index = 0; index < sizeof(pixels); index += 4) {
        if (pixels[index + 2] == 255 && pixels[index + 1] == 0) red++;
        if (pixels[index + 2] == 0 && pixels[index + 1] == 255) green++;
    }
    Require(red == 256 && green == 256, "offscreen display draws both color regions");
    CGContextRelease(bitmap);
    CGColorSpaceRelease(space);
    id unattached = [[NSClassFromString(@"CALayerContext") alloc] initWithFrame:NSMakeRect(0, 0, 1, 1)];
    NSUInteger beforeUnattached = flushes;
    [unattached performSelector:@selector(timer:) withObject:nil];
    Require(flushes == beforeUnattached, "unattached timer frame does not present");
    [unattached performSelector:@selector(invalidate)];
    [unattached release];
    fputs("FRAME OFFSCREEN DRAW/NO PRESENTATION PASS\n", stderr);
    fputs("FRAME OFFSCREEN READY\n", stderr);
    fflush(stderr);
    Require(WaitFor(@"/private/tmp/pomlet-frame-presentation-finish", YES), "final capture completed");

    Require(attachedFrames > beforeFrames, "scheduled timer frames ran");
    Require(flushes - beforeTimer == attachedFrames - beforeFrames,
            "each attached root timer frame presents exactly once");
    fprintf(stderr, "FRAME TIMER BATCHING PASS flushes=%lu frames=%lu\n",
            (unsigned long)(flushes - beforeTimer), (unsigned long)(attachedFrames - beforeFrames));
    [view.layer removeAllAnimations];
    view.wantsLayer = NO;
    CGImageRelease(blue);
    [window orderOut:nil];
    [window close];
    method_setImplementation(flush, (IMP)originalFlush);
    method_setImplementation(timer, (IMP)originalTimer);
    [child release];
    [view release];
    [window release];
    [pool drain];
    return 0;
}
