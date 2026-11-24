#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#include <unistd.h>

@interface CALayer (AnimationAdoptionTest)
- (void)_setContext:(id)context;
@end

static id oldContext;
static id newContext;
static NSUInteger oldTicks;
static NSUInteger newTicks;
static void (*originalTimer)(id, SEL, NSTimer *);

static id Field(id object, const char *name) {
    return object_getIvar(object, class_getInstanceVariable([object class], name));
}

static void ObserveTimer(id context, SEL selector, NSTimer *timer) {
    if (context == oldContext) oldTicks++;
    if (context == newContext) newTicks++;
    originalTimer(context, selector, timer);
}

static void Require(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "ANIMATION ADOPTION FAIL %s\n", message);
        exit(21);
    }
}

static BOOL WaitFor(NSString *path) {
    for (NSUInteger index = 0; index < 500; index++) {
        if ([[NSFileManager defaultManager] fileExistsAtPath:path]) return YES;
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    }
    return NO;
}

@interface RedView : NSView
@end
@implementation RedView
- (void)drawRect:(NSRect)rect {
    [[NSColor redColor] set];
    NSRectFill(self.bounds);
}
@end

@interface BlueView : NSView
@end
@implementation BlueView
- (void)drawRect:(NSRect)rect {
    [[NSColor blueColor] set];
    NSRectFill(self.bounds);
}
@end

static void CheckNegativeTransfers(void) {
    @autoreleasepool {
        BlueView *root = [[BlueView alloc] initWithFrame:NSMakeRect(0, 0, 16, 16)];
        RedView *child = [[RedView alloc] initWithFrame:NSMakeRect(0, 0, 16, 16)];
        root.wantsLayer = YES;
        child.wantsLayer = YES;
        id context = Field(root, "_layerContext");
        [root addSubview:child];
        Require(Field(context, "_timer") == nil,
                "unanimated context transfer does not create a timer");
        root.wantsLayer = NO;
        child.wantsLayer = NO;
        [child release];
        [root release];

        RedView *probe = [[RedView alloc] initWithFrame:NSMakeRect(0, 0, 16, 16)];
        probe.wantsLayer = YES;
        id probeContext = Field(probe, "_layerContext");
        CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"opacity"];
        animation.duration = 10;
        animation.fromValue = @0;
        animation.toValue = @1;
        [probe.layer addAnimation:animation forKey:@"opacity"];
        Require(Field(probeContext, "_timer") != nil, "probe animation starts a timer");
        [probeContext performSelector:@selector(invalidate)];
        [probe.layer _setContext:probeContext];
        Require(Field(probeContext, "_timer") == nil,
                "same-context binding does not restart an explicitly invalidated timer");
        probe.wantsLayer = NO;
        [probe release];
    }
    fputs("UNANIMATED AND SAME-CONTEXT TIMER NEGATIVE CONTROLS PASS\n", stderr);
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    [NSApplication sharedApplication];
    CheckNegativeTransfers();
    Method timerMethod = class_getInstanceMethod(NSClassFromString(@"CALayerContext"), @selector(timer:));
    originalTimer = (void *)method_setImplementation(timerMethod, (IMP)ObserveTimer);
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 32, 16)
            styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    window.title = @"oriel-animation-adoption-fixture";
    window.releasedWhenClosed = NO;
    [window orderFront:nil];
    BlueView *root = [[BlueView alloc] initWithFrame:NSMakeRect(0, 0, 32, 16)];
    RedView *child = [[RedView alloc] initWithFrame:NSMakeRect(0, 0, 16, 16)];
    root.wantsLayer = YES;
    child.wantsLayer = YES;
    oldContext = [Field(child, "_layerContext") retain];
    newContext = Field(root, "_layerContext");
    Require(oldContext != nil && newContext != nil && oldContext != newContext,
            "detached roots own distinct contexts");
    Require(Field(newContext, "_timer") == nil, "new root initially has no timer");

    CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"opacity"];
    animation.fromValue = @0;
    animation.toValue = @1;
    animation.duration = 1.0;
    animation.beginTime = CACurrentMediaTime();
    [child.layer addAnimation:animation forKey:@"opacity"];
    NSTimer *oldTimer = [Field(oldContext, "_timer") retain];
    Require(oldTimer != nil && oldTimer.valid, "animation starts detached owner's timer");
    [root addSubview:child];
    Require(!oldTimer.valid && Field(oldContext, "_timer") == nil,
            "joining the parent retires and invalidates the old owner timer");
    Require(Field(child, "_layerContext") == nil && Field(child.layer, "_context") == newContext,
            "attached child borrows its new root context");
    CAAnimation *adopted = [child.layer animationForKey:@"opacity"];
    Require(adopted != nil && adopted.beginTime == animation.beginTime &&
            adopted.duration == animation.duration &&
            [child.layer.animationKeys isEqual:@[@"opacity"]],
            "context transfer preserves the animation and its original epoch");
    fprintf(stderr, "ANIMATION ADOPTION oldTimerValid=%d newTimer=%p keys=%s\n",
            oldTimer.valid, Field(newContext, "_timer"), [[child.layer.animationKeys description] UTF8String]);
    window.contentView = root;
    [root display];
    fprintf(stderr, "ANIMATION ADOPTION INITIAL READY\n");
    fflush(stderr);
    Require(WaitFor(@"/private/tmp/oriel-animation-adoption-progress"), "initial capture completed");
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:1.15]];
    fprintf(stderr, "ANIMATION ADOPTION PROGRESS oldTicks=%lu newTicks=%lu animation=%p\n",
            (unsigned long)oldTicks, (unsigned long)newTicks,
            [child.layer animationForKey:@"opacity"]);
    fputs("ANIMATION ADOPTION PROGRESS READY\n", stderr);
    fflush(stderr);
    Require(WaitFor(@"/private/tmp/oriel-animation-adoption-finish"), "progress capture completed");
    Require(oldTicks == 0 && newTicks > 0, "only the new root advances the adopted animation");
    Require([child.layer animationForKey:@"opacity"] == nil,
            "adopted animation expires on the new root");
    [oldTimer release];
    CABasicAnimation *rollback = [CABasicAnimation animationWithKeyPath:@"opacity"];
    rollback.duration = 10;
    rollback.beginTime = CACurrentMediaTime();
    rollback.fromValue = @0;
    rollback.toValue = @1;
    [child.layer addAnimation:rollback forKey:@"opacity"];
    [child removeFromSuperview];
    id detached = Field(child, "_layerContext");
    Require(detached != nil && detached != newContext && Field(detached, "_timer") != nil,
            "detaching an animated child gives its independent root a timer");
    Require([child.layer animationForKey:@"opacity"].beginTime == rollback.beginTime,
            "detach preserves the rollback animation epoch");
    NSTimer *detachedTimer = [Field(detached, "_timer") retain];
    child.wantsLayer = NO;
    Require(!detachedTimer.valid, "disabling detached layering retires its timer");
    [detachedTimer release];
    [oldContext release];
    oldContext = nil;
    root.wantsLayer = NO;
    child.wantsLayer = NO;
    [window orderOut:nil];
    [window close];
    method_setImplementation(timerMethod, (IMP)originalTimer);
    [child release];
    [root release];
    [window release];
    [pool drain];
    fputs("ANIMATED VIEW REPARENT/TIMER EPOCH/PROGRESS PASS\n", stderr);
    return 0;
}
