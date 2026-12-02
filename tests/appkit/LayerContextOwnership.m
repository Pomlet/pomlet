#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#import <CoreGraphics/CoreGraphics.h>
#import <objc/runtime.h>

static void Require(BOOL condition, NSString *message) {
    if (!condition) {
        fprintf(stderr, "OWNERSHIP FAIL %s\n", [message UTF8String]);
        exit(21);
    }
}

static void Pump(void) {
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow:0.15];
    while ([end timeIntervalSinceNow] > 0)
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:end];
}

static void Fill(NSView *view, CGFloat red, CGFloat green) {
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(NULL, 32, 32, 8, 128, space,
            kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
    CGContextSetRGBFillColor(context, red, green, 0, 1);
    CGContextFillRect(context, CGRectMake(0, 0, 32, 32));
    CGImageRef image = CGBitmapContextCreateImage(context);
    view.layer.contents = (id)image;
    CGImageRelease(image);
    CGContextRelease(context);
    CGColorSpaceRelease(space);
}

#ifdef POMLET_OWNED
static id OwnContext(NSView *view) {
    return object_getIvar(view, class_getInstanceVariable([NSView class], "_layerContext"));
}

static void Flush(NSView *view) {
    [OwnContext(view) performSelector:@selector(render)];
    [OwnContext(view) performSelector:@selector(flush)];
}
#else
static void Flush(NSView *view) {
    [view displayIfNeeded];
    [CATransaction flush];
}
#endif

#ifndef POMLET_OWNED
static void CheckPixels(NSView *root) {
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    unsigned char pixels[96 * 64 * 4] = {0};
    CGContextRef context = CGBitmapContextCreate(pixels, 96, 64, 8, 96 * 4,
            space, kCGImageAlphaPremultipliedLast);
    [root.layer renderInContext:context];
    size_t redPixels = 0;
    size_t greenPixels = 0;
    for (size_t i = 0; i < sizeof(pixels); i += 4) {
        if (pixels[i] > 240 && pixels[i + 1] < 10 && pixels[i + 3] > 240)
            redPixels++;
        if (pixels[i] < 10 && pixels[i + 1] > 240 && pixels[i + 3] > 240)
            greenPixels++;
    }
    fprintf(stderr, "NATIVE PIXELS red=%zu green=%zu\n", redPixels, greenPixels);
    Require(redPixels == 1024 && greenPixels == 1024,
            @"merged tree preserves both full image tiles");
    CGContextRelease(context);
    CGColorSpaceRelease(space);
    fprintf(stderr, "NATIVE MERGED RED/GREEN PIXELS PASS\n");
}
#endif

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    [NSApplication sharedApplication];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 96, 64)
            styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
#ifndef POMLET_OWNED
    [window setFrameOrigin:NSMakePoint(-10000, -10000)];
#endif
    window.title = @"pomlet-context-ownership-fixture";
    window.releasedWhenClosed = NO;
    NSView *root = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 96, 64)];
    NSView *red = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 32, 32)];
    NSView *green = [[NSView alloc] initWithFrame:NSMakeRect(32, 0, 32, 32)];
    root.layer = [CALayer layer];
    red.layer = [CALayer layer];
    green.layer = [CALayer layer];
    root.wantsLayer = YES;
    red.wantsLayer = YES;
    green.wantsLayer = YES;
    root.layer.frame = root.bounds;
    red.layer.frame = red.frame;
    green.layer.frame = green.frame;
    Fill(red, 1, 0);
    Fill(green, 0, 1);
    [CATransaction commit];

    // Render both detached trees before joining them: texture IDs are context local.
    Flush(red);
    Flush(green);
#ifdef POMLET_OWNED
    id redContext = OwnContext(red);
    id greenContext = OwnContext(green);
    Require(redContext != nil && greenContext != nil && redContext != greenContext,
            @"detached roots have distinct contexts");
    id rootContext = OwnContext(root);
    Require([rootContext isKindOfClass:NSClassFromString(@"CALayerContext")],
            @"root owns a real CALayerContext");
#endif
    [root addSubview:red];
    [root addSubview:green];
#ifdef POMLET_OWNED
    Require(red.layer.superlayer == root.layer && green.layer.superlayer == root.layer,
            @"already layered children attach to the parent layer");
    Require(OwnContext(red) == nil && OwnContext(green) == nil,
            @"attached children retire their own contexts");
    Require(OwnContext(root) == rootContext, @"joining reuses the root context");
#endif
    [window orderFront:nil];
    window.contentView = root;
    Flush(root);
    Pump();
    fprintf(stderr, "PUBLIC TREE root=%p redSuper=%p greenSuper=%p sublayers=%lu\n",
            root.layer, red.layer.superlayer, green.layer.superlayer,
            (unsigned long)root.layer.sublayers.count);
#ifndef POMLET_OWNED
    CheckPixels(root);
#endif
    fprintf(stderr, "OWNERSHIP MERGED RED/GREEN READY\n");

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [red removeFromSuperview];
    Require(red.layer.superlayer == nil, @"detached layer leaves old tree");
#ifdef POMLET_OWNED
    Require(OwnContext(red) != nil && OwnContext(root) == rootContext,
            @"detach creates one independent root context");
#endif
    NSView *other = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 32, 32)];
    other.layer = [CALayer layer];
    other.wantsLayer = YES;
    [other addSubview:red];
#ifdef POMLET_OWNED
    Require(red.layer.superlayer == other.layer, @"reparent attaches to new layer");
    Require(OwnContext(red) == nil, @"reparent retires detached context");
#endif
    [root addSubview:red];
    CALayer *replacement = [CALayer layer];
    replacement.frame = root.bounds;
    root.layer = replacement;
#ifdef POMLET_OWNED
    Require(red.layer.superlayer == replacement && green.layer.superlayer == replacement,
            @"replacement adopts retained children");
    Require(OwnContext(root) == rootContext, @"layer replacement reuses root context");
    Require(object_getIvar(rootContext, class_getInstanceVariable([rootContext class], "_layer")) == replacement,
            @"root context points at replacement layer");
#endif
    [CATransaction commit];
    Flush(root);
    Pump();
#ifndef POMLET_OWNED
    CheckPixels(root);
#endif
    Require(red.layer.superlayer == replacement && green.layer.superlayer == replacement,
            @"displayed replacement adopts retained children");
    fprintf(stderr, "OWNERSHIP FINAL RED/GREEN READY\n");
    if (getenv("POMLET_CAPTURE_PAUSE") != NULL)
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:4]];
#ifdef POMLET_OWNED
    root.layer = nil;
    Require(OwnContext(root) == nil, @"nil layer replacement retires root context");
#endif
    [window orderOut:nil];
    [window close];
    [other release];
    [red release];
    [green release];
    [root release];
    [window release];
    fprintf(stderr, "LAYER ATTACH/REPARENT/DETACH/REPLACE IDENTITY PASS\n");
    [pool drain];
    return 0;
}
