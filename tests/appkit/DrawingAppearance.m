#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#include <stdio.h>
#include <string.h>

static unsigned failures;
static void check(BOOL ok, const char *message) {
    if (!ok) {
        fprintf(stderr, "FAIL %s\n", message);
        failures++;
    }
}

// A custom dynamic color avoids relying on the independent, currently stubbed
// NSColor colorWithName:dynamicProvider: implementation in this runtime.
@interface AppearanceColor : NSColor
@end
@implementation AppearanceColor
- (CGColorRef)CGColor {
    BOOL dark = [[[NSAppearance currentDrawingAppearance] name]
            isEqualToString:NSAppearanceNameDarkAqua];
    return [(dark ? [NSColor redColor] : [NSColor blueColor]) CGColor];
}
@end

@interface AppearanceView : NSView {
@public
    NSString *expected;
    unsigned draws;
    unsigned updates;
    BOOL layerUpdates;
    BOOL raises;
    AppearanceView *nested;
    NSGraphicsContext *nestedContext;
}
- (void)recordAppearance;
@end
@implementation AppearanceView
- (BOOL)wantsUpdateLayer { return layerUpdates; }
- (void)recordAppearance {
    check([[[NSAppearance currentDrawingAppearance] name] isEqualToString:expected],
            "callback uses view effectiveAppearance");
    if (nested != nil) {
        [nested displayRectIgnoringOpacity:[nested bounds] inContext:nestedContext];
        check([[[NSAppearance currentDrawingAppearance] name] isEqualToString:expected],
                "nested drawing restores caller appearance");
    }
    if (raises)
        [NSException raise:@"AppearanceTest" format:@"drawing callback exception"];
}
- (void)drawRect:(NSRect)rect {
    draws++;
    [self recordAppearance];
    AppearanceColor *color = [[[AppearanceColor alloc] init] autorelease];
    CGContextRef port = [[NSGraphicsContext currentContext] CGContext];
    CGContextSetFillColorWithColor(port, [color CGColor]);
    // Damage may extend outside bounds when clipsToBounds is NO. Keep
    // neighboring test swatches independent of that supported behavior.
    CGContextFillRect(port, NSRectToCGRect(NSIntersectionRect(rect, [self bounds])));
}
- (void)updateLayer {
    updates++;
    [self recordAppearance];
    AppearanceColor *color = [[[AppearanceColor alloc] init] autorelease];
    [[self layer] setBackgroundColor:[color CGColor]];
}
@end

static AppearanceView *view(NSRect frame, NSString *name) {
    AppearanceView *result = [[[AppearanceView alloc] initWithFrame:frame] autorelease];
    result->expected = name;
    return result;
}

static void checkBeforeApplication(void) {
    check(NSApp == nil, "offscreen case starts without NSApplication");
    unsigned char pixels[8 * 8 * 4] = {0};
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CGContextRef port = CGBitmapContextCreate(pixels, 8, 8, 8, 32, rgb,
            kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(rgb);
    check(port != NULL, "offscreen context exists before NSApplication");
    NSGraphicsContext *context = [NSGraphicsContext graphicsContextWithCGContext:port flipped:NO];
    AppearanceView *root = view(NSMakeRect(0, 0, 8, 8), NSAppearanceNameAqua);
    check(root.effectiveAppearance != nil, "detached view has a drawing appearance before NSApplication");
    [root displayRectIgnoringOpacity:root.bounds inContext:context];
    check(root->draws == 1 && pixels[2] > 240 && pixels[3] == 255,
            "offscreen drawRect runs and paints before NSApplication");
    memset(pixels, 0, sizeof(pixels));
    root->layerUpdates = YES;
    [root displayRectIgnoringOpacity:root.bounds inContext:context];
    check(root->updates == 1 && pixels[2] > 240 && pixels[3] == 255,
            "offscreen updateLayer runs and paints before NSApplication");
    check(NSApp == nil, "offscreen drawing does not create NSApplication");
    CGContextRelease(port);
}

int main(void) {
    @autoreleasepool {
        checkBeforeApplication();
        [NSApplication sharedApplication];
        NSAppearance *aqua = [NSAppearance appearanceNamed:NSAppearanceNameAqua];
        NSAppearance *dark = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
        NSAppearance *outer = [NSAppearance appearanceNamed:NSAppearanceNameVibrantLight];
        NSRect bounds = NSMakeRect(0, 0, 32, 32);
        unsigned char pixels[32 * 32 * 4];
        memset(pixels, 0, sizeof(pixels));
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        CGContextRef port = CGBitmapContextCreate(pixels, 32, 32, 8, 32 * 4,
                space, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
        check(port != NULL, "bitmap context exists");
        NSGraphicsContext *context = [NSGraphicsContext graphicsContextWithCGContext:port flipped:NO];
        NSWindow *window = [[[NSWindow alloc] initWithContentRect:bounds
                styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO] autorelease];
        AppearanceView *root = view(bounds, NSAppearanceNameDarkAqua);
        [root setAppearance:dark];
        [window setContentView:root];
        AppearanceView *inherited = view(NSMakeRect(0, 0, 12, 32), NSAppearanceNameDarkAqua);
        AppearanceView *explicitAqua = view(NSMakeRect(16, 0, 16, 32), NSAppearanceNameAqua);
        [explicitAqua setAppearance:aqua];
        [root addSubview:inherited];
        [root addSubview:explicitAqua];
        AppearanceView *nested = view(bounds, NSAppearanceNameAqua);
        [nested setAppearance:aqua];
        root->nested = nested;
        root->nestedContext = context;

        [outer performAsCurrentDrawingAppearance:^{
            [root displayRectIgnoringOpacity:bounds inContext:context];
            check([NSAppearance currentDrawingAppearance] == outer, "offscreen display restores previous appearance");
        }];
        check(root->draws && inherited->draws && explicitAqua->draws && nested->draws,
                "drawRect explicit, inherited and nested views all ran");
        check(pixels[4 * (8 + 16 * 32)] > 240 && pixels[4 * (8 + 16 * 32) + 2] < 10,
                "inherited DarkAqua resolves dynamic color to red");
        check(pixels[4 * (24 + 16 * 32)] < 10 && pixels[4 * (24 + 16 * 32) + 2] > 240,
                "explicit Aqua resolves dynamic color to blue");

        root->nested = nil;
        unsigned oldDraws = root->draws;
        [outer performAsCurrentDrawingAppearance:^{
            [root displayRectIgnoringOpacity:bounds];
            check([NSAppearance currentDrawingAppearance] == outer, "window display restores previous appearance");
        }];
        check(root->draws > oldDraws, "window drawRect route ran");

        AppearanceView *layer = view(bounds, NSAppearanceNameDarkAqua);
        [layer setAppearance:dark];
        layer->layerUpdates = YES;
        [layer setWantsLayer:YES];
        [window setContentView:layer];
        [outer performAsCurrentDrawingAppearance:^{
            [layer displayRectIgnoringOpacity:bounds inContext:context];
            check([NSAppearance currentDrawingAppearance] == outer, "offscreen updateLayer restores previous appearance");
            unsigned oldUpdates = layer->updates;
            [layer displayRectIgnoringOpacity:bounds];
            check(layer->updates > oldUpdates, "window updateLayer route ran");
            check([NSAppearance currentDrawingAppearance] == outer, "window updateLayer restores previous appearance");
        }];
        check(layer->updates >= 2 && layer->draws == 0, "updateLayer routes do not invoke drawRect");

        // Exercise exception restoration last: existing display code itself does
        // not unwind all its CGContext/focus state after a callback exception.
        for (AppearanceView *throwing in @[root, layer]) {
            throwing->raises = YES;
            [outer performAsCurrentDrawingAppearance:^{
                BOOL caught = NO;
                @try {
                    [throwing displayRectIgnoringOpacity:bounds inContext:context];
                } @catch (NSException *exception) {
                    caught = [[exception name] isEqualToString:@"AppearanceTest"];
                }
                check(caught, "callback exception propagated");
                check([NSAppearance currentDrawingAppearance] == outer, "exception restores previous appearance");
            }];
        }
        fprintf(stdout, "%s drawing appearance (%u failures)\n", failures ? "FAIL" : "PASS", failures);
        // The bitmap context can remain installed after the deliberate exception.
        [NSGraphicsContext setCurrentContext:nil];
        CGContextRelease(port);
        CGColorSpaceRelease(space);
    }
    return failures ? 1 : 0;
}
