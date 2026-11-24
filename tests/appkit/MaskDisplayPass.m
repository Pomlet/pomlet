#import <AppKit/AppKit.h>
#import <objc/runtime.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>

@interface NSView (PassFixture)
- (void)_lockFocusInContext:(NSGraphicsContext *)context;
@end

static NSGraphicsContext *bitmap;
static NSMutableArray *tokens;
static CGImageRef maskImage;
static BOOL reentry;

@interface DrawingView : NSView
@end
@implementation DrawingView
- (BOOL)canDraw { return YES; }
- (NSRect)visibleRect { return self.bounds; }
- (void)lockFocus { [self _lockFocusInContext:bitmap]; }
- (void)drawRect:(NSRect)rect {
    [[NSColor redColor] setFill];
    NSRectFill(rect);
}
@end

@interface MaskRoot : DrawingView
@property BOOL failBeforeDraw;
@end
@implementation MaskRoot
- (BOOL)canDraw {
    if (_failBeforeDraw)
        [NSException raise:@"OwnedPassControl" format:@"controlled display failure"];
    return YES;
}
- (NSRect)_darlingAlphaMaskBounds { return self.bounds; }
- (CGImageRef)_darlingAlphaMaskImage { return maskImage; }
- (CGImageRef)_darlingAlphaMaskImageForDisplayPass:(NSObject *)pass {
    [tokens addObject:pass];
    return maskImage;
}
@end

@interface OverrideView : DrawingView
@property BOOL entered;
@end
@implementation OverrideView
- (void)displayRectIgnoringOpacity:(NSRect)rect {
    if (!_entered) {
        _entered = YES;
        [self displayRectIgnoringOpacity:rect];
        _entered = NO;
    }
    [super displayRectIgnoringOpacity:rect];
}
@end

@interface ReentrantView : DrawingView
@property(nonatomic, weak) MaskRoot *root;
@end
@implementation ReentrantView
- (void)drawRect:(NSRect)rect {
    if (!reentry) {
        reentry = YES;
        [_root displayRectIgnoringOpacity:_root.bounds];
        reentry = NO;
    }
    [super drawRect:rect];
}
@end

static NSUInteger uniqueTokens(void) {
    return [[NSSet setWithArray:tokens] count];
}

@interface NSGraphicsContext (FocusFixture)
- (NSMutableArray *)focusStack;
@end

// Supplies only the owned window services required by default NSView focus.
// No native window or display connection is constructed.
@interface BitmapWindow : NSObject
@property(nonatomic, strong) NSGraphicsContext *graphics;
@end
@implementation BitmapWindow
- (NSGraphicsContext *)graphicsContext { return _graphics; }
- (void)setViewsNeedDisplay:(BOOL)flag {}
- (void)invalidateCursorRectsForView:(NSView *)view {}
- (void)recalculateKeyViewLoop {}
- (void)flushWindow {}
@end

@interface DefaultPaintView : NSView
@end
@implementation DefaultPaintView
- (BOOL)canDraw { return YES; }
- (NSRect)visibleRect { return self.bounds; }
- (void)drawRect:(NSRect)rect {
    CGContextRef context = [[NSGraphicsContext currentContext] CGContext];
    CGContextSetRGBFillColor(context, 1, 0.25, 0.5, 1);
    CGContextFillRect(context, self.bounds);
}
@end

@interface DefaultMaskView : DefaultPaintView
@property(nonatomic, assign) CGImageRef coverage;
@property(nonatomic, assign) CGPathRef shape;
@property(nonatomic, strong) NSMutableArray *observedClips;
@property CGAffineTransform effect;
@property(nonatomic, strong) DefaultMaskView *focusCallback;
@end
@implementation DefaultMaskView
- (void)setUpGState {
    [super setUpGState];
    if (_focusCallback) {
        [_focusCallback lockFocus];
        [_focusCallback unlockFocus];
    }
    CGContextConcatCTM([[NSGraphicsContext currentContext] CGContext], _effect);
}
- (CGPathRef)_darlingClippingPath { return _shape; }
- (BOOL)_darlingClippingEvenOdd { return NO; }
- (NSRect)_darlingAlphaMaskBounds { return self.bounds; }
- (CGImageRef)_darlingAlphaMaskImage {
    if (_observedClips)
        [_observedClips addObject:[NSValue valueWithRect:CGContextGetClipBoundingBox([[NSGraphicsContext currentContext] CGContext])]];
    return _coverage;
}
@end

@interface CustomFocusView : DefaultMaskView
@property unsigned focusCalls;
@property(nonatomic, strong) DefaultMaskView *displayCallback;
@end
@implementation CustomFocusView
- (void)lockFocus {
    _focusCalls++;
    if (_displayCallback)
        [_displayCallback displayRectIgnoringOpacity:NSMakeRect(2, 3, 6, 5)];
    [super lockFocus];
}
@end

@interface PrivateFocusView : DefaultMaskView
@property unsigned focusCalls;
@end
@implementation PrivateFocusView
- (void)_lockFocusInContext:(NSGraphicsContext *)context {
    _focusCalls++;
    [super _lockFocusInContext:context];
}
@end

@interface RenderedFocusView : DefaultMaskView
@end
@implementation RenderedFocusView
- (NSRect)_darlingRenderedSubtreeBounds { return self.bounds; }
- (CGImageRef)_darlingRenderedSubtreeImage { return self.coverage; }
@end

static void attachBitmapWindow(NSView *view, id window) {
    Ivar ivar = class_getInstanceVariable([NSView class], "_window");
    assert(ivar);
    object_setIvar(view, ivar, window);
    for (NSView *child in [view subviews])
        attachBitmapWindow(child, window);
}

static CGImageRef makeFocusCoverage(CGColorSpaceRef space) {
    unsigned char pixels[48 * 40 * 4] = {0};
    for (unsigned y = 0; y < 40; y++)
        for (unsigned x = 0; x < 48; x++)
            pixels[(y * 48 + x) * 4 + 3] = (x * 19 + y * 31 + 53) % 251;
    CFDataRef data = CFDataCreate(NULL, pixels, sizeof(pixels));
    CGDataProviderRef provider = CGDataProviderCreateWithCFData(data);
    CFRelease(data);
    CGImageRef result = CGImageCreate(48, 40, 8, 32, 48 * 4, space,
            kCGImageAlphaPremultipliedLast, provider, NULL, false, kCGRenderingIntentDefault);
    CGDataProviderRelease(provider);
    assert(result);
    return result;
}

static void assertFocusRestored(NSGraphicsContext *graphics, NSGraphicsContext *previous) {
    assert([[graphics focusStack] count] == 0);
    assert([NSGraphicsContext currentContext] == previous);
    CGAffineTransform ctm = CGContextGetCTM([graphics CGContext]);
    assert(CGAffineTransformEqualToTransform(ctm, CGAffineTransformIdentity));
}

static void checkFocusPixels(DefaultMaskView *view, CGContextRef context, NSRect dirty) {
    unsigned char full[48 * 40 * 4], crop[48 * 40 * 4], backing[4];
    void *bytes = CGBitmapContextGetData(context);
    CGContextClearRect(context, CGRectMake(0, 0, 48, 40));
    CGContextSetRGBFillColor(context, 0.125, 0.25, 0.375, 1);
    CGContextFillRect(context, CGRectMake(0, 0, 48, 40));
    memcpy(backing, bytes, sizeof(backing));
    [view displayRectIgnoringOpacity:view.bounds];
    memcpy(full, bytes, sizeof(full));

    CGContextClearRect(context, CGRectMake(0, 0, 48, 40));
    CGContextSaveGState(context);
    CGContextConcatCTM(context, view.effect);
    CGContextClipToRect(context, dirty);
    CGContextSetRGBFillColor(context, 1, 1, 1, 1);
    CGContextFillRect(context, CGRectMake(-100, -100, 200, 200));
    CGContextRestoreGState(context);
    memcpy(crop, bytes, sizeof(crop));

    CGContextClearRect(context, CGRectMake(0, 0, 48, 40));
    CGContextSetRGBFillColor(context, 0.125, 0.25, 0.375, 1);
    CGContextFillRect(context, CGRectMake(0, 0, 48, 40));
    [view displayRectIgnoringOpacity:dirty];
    unsigned ink = 0;
    for (unsigned pixel = 0; pixel < 48 * 40; pixel++) {
        unsigned char *actual = (unsigned char *)bytes + pixel * 4;
        assert(crop[pixel * 4 + 3] == 0 || crop[pixel * 4 + 3] == 255);
        for (unsigned component = 0; component < 4; component++)
            assert(actual[component] == (crop[pixel * 4 + 3] ? full[pixel * 4 + component] : backing[component]));
        ink += memcmp(actual, backing, sizeof(backing)) != 0;
    }
    assert(ink > 0);
}

static void checkDirtyFocus(void) {
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(NULL, 48, 40, 8, 48 * 4, space, kCGImageAlphaPremultipliedLast);
    assert(context);
    NSGraphicsContext *graphics = [NSGraphicsContext graphicsContextWithCGContext:context flipped:NO];
    NSGraphicsContext *previous = [NSGraphicsContext currentContext];
    BitmapWindow *window = [BitmapWindow new];
    window.graphics = graphics;
    CGImageRef coverage = makeFocusCoverage(space);
    DefaultMaskView *view = [[DefaultMaskView alloc] initWithFrame:NSMakeRect(0, 0, 48, 40)];
    view.effect = CGAffineTransformIdentity;
    view.coverage = coverage;
    view.observedClips = [NSMutableArray array];
    attachBitmapWindow(view, window);
    NSRect small = NSMakeRect(12, 10, 8, 6);
    [view displayRectIgnoringOpacity:small];
    assert(view.observedClips.count == 1);
    assert(NSEqualRects([view.observedClips[0] rectValue], small));
    assertFocusRestored(graphics, previous);
    checkFocusPixels(view, context, small);
    checkFocusPixels(view, context, NSMakeRect(5, 4, 31, 27));
    view.effect = CGAffineTransformMake(1.25, 0, 0, 0.8, 0.25, 0.5);
    checkFocusPixels(view, context, NSMakeRect(12.25, 10.5, 8.25, 6.75));
    view.effect = CGAffineTransformIdentity;
    CGMutablePathRef shape = CGPathCreateMutable();
    CGPathAddEllipseInRect(shape, NULL, CGRectMake(2, 2, 44, 36));
    view.shape = shape;
    checkFocusPixels(view, context, NSMakeRect(2, 4, 16, 16));
    view.shape = NULL;
    CGPathRelease(shape);
    [view.observedClips removeAllObjects];
    [view lockFocus];
    assert(NSEqualRects([view.observedClips[0] rectValue], view.bounds));
    [view unlockFocus];
    assertFocusRestored(graphics, previous);

    DefaultMaskView *nested = [[DefaultMaskView alloc] initWithFrame:view.frame];
    nested.effect = CGAffineTransformIdentity;
    nested.coverage = coverage;
    nested.observedClips = [NSMutableArray array];
    attachBitmapWindow(nested, window);
    view.focusCallback = nested;
    [view.observedClips removeAllObjects];
    [view displayRectIgnoringOpacity:small];
    assert(NSEqualRects([nested.observedClips[0] rectValue], nested.bounds));
    assert(NSEqualRects([view.observedClips[0] rectValue], small));
    view.focusCallback = nil;
    assertFocusRestored(graphics, previous);

    CustomFocusView *custom = [[CustomFocusView alloc] initWithFrame:view.frame];
    custom.effect = CGAffineTransformIdentity;
    custom.coverage = coverage;
    custom.observedClips = [NSMutableArray array];
    custom.displayCallback = nested;
    attachBitmapWindow(custom, window);
    [nested.observedClips removeAllObjects];
    [custom displayRectIgnoringOpacity:small];
    assert(custom.focusCalls == 1);
    assert(NSEqualRects([nested.observedClips[0] rectValue], NSMakeRect(2, 3, 6, 5)));
    assert(NSEqualRects([custom.observedClips[0] rectValue], custom.bounds));
    assertFocusRestored(graphics, previous);

    PrivateFocusView *privateFocus = [[PrivateFocusView alloc] initWithFrame:view.frame];
    privateFocus.effect = CGAffineTransformIdentity;
    privateFocus.coverage = coverage;
    privateFocus.observedClips = [NSMutableArray array];
    attachBitmapWindow(privateFocus, window);
    [privateFocus displayRectIgnoringOpacity:small];
    assert(privateFocus.focusCalls == 1);
    assert(NSEqualRects([privateFocus.observedClips[0] rectValue], privateFocus.bounds));
    assertFocusRestored(graphics, previous);

    custom.displayCallback = nil;
    CGAffineTransform fallbacks[] = {
        CGAffineTransformMake(0, 1, -1, 0, 40.25, 0.5),
        CGAffineTransformMake(1, 0, 0.25, 1, 0.5, 0.25)
    };
    for (unsigned index = 0; index < 2; index++) {
        view.effect = fallbacks[index];
        custom.effect = fallbacks[index];
        [view.observedClips removeAllObjects];
        [view lockFocus];
        NSRect original = [view.observedClips[0] rectValue];
        [view unlockFocus];
        [view.observedClips removeAllObjects];
        CGContextClearRect(context, CGRectMake(0, 0, 48, 40));
        [view displayRectIgnoringOpacity:small];
        assert(NSEqualRects([view.observedClips[0] rectValue], original));
        unsigned char fallback[48 * 40 * 4];
        memcpy(fallback, CGBitmapContextGetData(context), sizeof(fallback));
        CGContextClearRect(context, CGRectMake(0, 0, 48, 40));
        [custom displayRectIgnoringOpacity:small];
        assert(memcmp(fallback, CGBitmapContextGetData(context), sizeof(fallback)) == 0);
        assertFocusRestored(graphics, previous);
    }
    view.effect = CGAffineTransformIdentity;

    DefaultMaskView *ancestor = [[DefaultMaskView alloc] initWithFrame:view.frame];
    ancestor.effect = CGAffineTransformIdentity;
    ancestor.coverage = coverage;
    DefaultPaintView *child = [[DefaultPaintView alloc] initWithFrame:view.bounds];
    [ancestor addSubview:child];
    attachBitmapWindow(ancestor, window);
    checkFocusPixels(ancestor, context, small);
    checkFocusPixels(ancestor, context, NSMakeRect(5, 4, 31, 27));
    assertFocusRestored(graphics, previous);

    view.coverage = NULL;
    CGContextClearRect(context, CGRectMake(0, 0, 48, 40));
    [view displayRectIgnoringOpacity:small];
    unsigned char *bytes = CGBitmapContextGetData(context);
    for (unsigned pixel = 0; pixel < 48 * 40; pixel++)
        assert(bytes[pixel * 4 + 3] == 0);
    view.coverage = coverage;

    RenderedFocusView *group = [[RenderedFocusView alloc] initWithFrame:view.frame];
    group.effect = CGAffineTransformIdentity;
    group.coverage = coverage;
    group.observedClips = [NSMutableArray array];
    attachBitmapWindow(group, window);
    [group displayRectIgnoringOpacity:small];
    assert(NSEqualRects([group.observedClips[0] rectValue], group.bounds));
    assertFocusRestored(graphics, previous);

    for (NSView *item in @[view, nested, custom, privateFocus, ancestor, group])
        attachBitmapWindow(item, nil);
    CGImageRelease(coverage);
    CGContextRelease(context);
    CGColorSpaceRelease(space);
    puts("DIRTY FOCUS PIXELS SCOPE REENTRY FALLBACK GROUP PASS");
}

int main(void) {
    @autoreleasepool {
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        CGContextRef cg = CGBitmapContextCreate(NULL, 48, 40, 8, 0, space, kCGImageAlphaPremultipliedLast);
        CGContextSetRGBFillColor(cg, 1, 1, 1, 1);
        CGContextFillRect(cg, CGRectMake(4, 4, 40, 32));
        maskImage = CGBitmapContextCreateImage(cg);
        CGContextClearRect(cg, CGRectMake(0, 0, 48, 40));
        bitmap = [NSGraphicsContext graphicsContextWithCGContext:cg flipped:NO];
        tokens = [NSMutableArray array];
        MaskRoot *root = [[MaskRoot alloc] initWithFrame:NSMakeRect(0, 0, 48, 40)];
        for (int i = 0; i < 3; i++)
            [root addSubview:[[DrawingView alloc] initWithFrame:NSMakeRect(i * 12, 0, 12, 40)]];
        [root displayRectIgnoringOpacity:root.bounds];
        assert(tokens.count == 4 && uniqueTokens() == 1);
        NSObject *firstPass = tokens[0];
        [root displayRectIgnoringOpacity:root.bounds];
        assert(tokens.count == 8 && uniqueTokens() == 2 && tokens[4] != firstPass);

        [tokens removeAllObjects];
        OverrideView *override = [[OverrideView alloc] initWithFrame:NSMakeRect(0, 0, 12, 40)];
        [root addSubview:override];
        [root displayRectIgnoringOpacity:root.bounds];
        assert(tokens.count == 6 && uniqueTokens() == 3);
        [override removeFromSuperview];

        [tokens removeAllObjects];
        ReentrantView *nested = [[ReentrantView alloc] initWithFrame:NSMakeRect(0, 0, 12, 40)];
        nested.root = root;
        [root addSubview:nested];
        [root displayRectIgnoringOpacity:root.bounds];
        assert(uniqueTokens() == 2);
        [nested removeFromSuperview];

        root.failBeforeDraw = YES;
        @try {
            [root displayRectIgnoringOpacity:root.bounds];
            assert(NO);
        } @catch (NSException *exception) {
            assert([exception.name isEqualToString:@"OwnedPassControl"]);
        }
        root.failBeforeDraw = NO;
        [tokens removeAllObjects];
        [root displayRectIgnoringOpacity:root.bounds];
        assert(tokens.count == 4 && uniqueTokens() == 1);

        [tokens removeAllObjects];
        [root displayRectIgnoringOpacity:root.bounds inContext:bitmap];
        assert(tokens.count == 1);
        NSObject *explicitPass = tokens[0];
        [root displayRectIgnoringOpacity:root.bounds inContext:bitmap];
        assert(tokens.count == 2 && tokens[1] != explicitPass);
        checkDirtyFocus();
        CGImageRelease(maskImage);
        CGContextRelease(cg);
        CGColorSpaceRelease(space);
        puts("DISPLAY PASS SCOPE PASS");
    }
    return 0;
}
