#import <AppKit/AppKit.h>
#import <objc/runtime.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static void check(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "MENU CANCEL FAIL %s\n", message);
        exit(28);
    }
}

// The active-loop check runs only on Darling. Its window boundary is unshown;
// menu selection, tracking, run-loop timers and the application queue are real.
static NSMenu *trackingMenu;
static NSView *trackingView;
@interface NSView (MenuTrackingFixture)
- (NSMenuItem *)trackForEvent:(NSEvent *)event;
- (NSUInteger)selectedItemIndex;
- (void)setSelectedItemIndex:(NSUInteger)index;
@end

@interface TrackingWindow : NSObject {
@public
    BOOL acceptsMouseMovedEvents;
    NSUInteger waits;
    BOOL throwFromWait;
}
@end
@implementation TrackingWindow
- (BOOL)acceptsMouseMovedEvents { return acceptsMouseMovedEvents; }
- (void)setAcceptsMouseMovedEvents:(BOOL)value { acceptsMouseMovedEvents = value; }
- (void)_invalidateTrackingAreas {}
- (NSPoint)convertBaseToScreen:(NSPoint)point { return point; }
- (NSPoint)convertScreenToBase:(NSPoint)point { return point; }
- (NSEvent *)nextEventMatchingMask:(NSEventMask)mask {
    check(++waits <= 2, "tracking must not remain blocked");
    check(trackingView.selectedItemIndex == 0, "enabled item is highlighted before cancellation");
    if (throwFromWait)
        [NSException raise:@"PomletTrackingException" format:@"Owned fixture exception"];
    return [NSApp nextEventMatchingMask:mask untilDate:[NSDate dateWithTimeIntervalSinceNow:0.6]
                               inMode:NSEventTrackingRunLoopMode dequeue:YES];
}
@end
static TrackingWindow *trackingWindow;

@interface TrackingSurface : NSView
@end
@implementation TrackingSurface
- (NSMenu *)menu { return trackingMenu; }
- (NSWindow *)window { return (NSWindow *)trackingWindow; }
- (NSScreen *)_screenForPoint:(NSPoint)point { return nil; }
- (NSPoint)convertPoint:(NSPoint)point fromView:(NSView *)view { return point; }
- (NSUInteger)itemIndexAtPoint:(NSPoint)point rect:(NSRect *)rect {
    *rect = self.bounds;
    return 0;
}
- (id)viewAtSelectedIndexPositionOnScreen:(NSScreen *)screen { return nil; }
- (void)setNeedsDisplay:(BOOL)value {}
@end

static void checkActiveLoop(BOOL withoutAnimation, BOOL throwFromWait) {
    Class testClass = NSClassFromString(@"PomletTrackingSurface");
    if (testClass == Nil) {
        Class base = NSClassFromString(@"NSMenuView");
        check(base != Nil && [base instancesRespondToSelector:@selector(trackForEvent:)], "Darling tracking view is present");
        testClass = objc_allocateClassPair(base, "PomletTrackingSurface", 0);
        unsigned count = 0;
        Method *methods = class_copyMethodList([TrackingSurface class], &count);
        for (unsigned i = 0; i < count; i++)
            class_addMethod(testClass, method_getName(methods[i]), method_getImplementation(methods[i]), method_getTypeEncoding(methods[i]));
        free(methods);
        objc_registerClassPair(testClass);
    }
    NSMenu *parent = [[NSMenu alloc] initWithTitle:@"Owned fixture parent"];
    trackingMenu = [[NSMenu alloc] initWithTitle:@"Owned fixture child"];
    NSMenuItem *branch = [parent addItemWithTitle:@"Child" action:NULL keyEquivalent:@""];
    [parent setSubmenu:trackingMenu forItem:branch];
    trackingMenu.autoenablesItems = NO;
    [trackingMenu addItemWithTitle:@"Must not be selected" action:NULL keyEquivalent:@""].enabled = YES;
    NSView *view = [[testClass alloc] initWithFrame:NSMakeRect(0, 0, 200, 30)];
    [view setBoundsOrigin:NSMakePoint(-10, -10)];
    trackingView = view;
    trackingWindow = [TrackingWindow new];
    trackingWindow->throwFromWait = throwFromWait;
    [view setSelectedItemIndex:0];
    __block BOOL cancelled = NO;
    NSTimer *timer = [NSTimer timerWithTimeInterval:0.02 repeats:NO block:^(NSTimer *timer) {
        cancelled = YES;
        if (withoutAnimation)
            [parent cancelTrackingWithoutAnimation];
        else
            [trackingMenu cancelTracking];
    }];
    [[NSRunLoop currentRunLoop] addTimer:timer forMode:NSEventTrackingRunLoopMode];
    NSEvent *down = [NSEvent mouseEventWithType:NSEventTypeLeftMouseDown location:NSMakePoint(10, 10)
        modifierFlags:0 timestamp:0 windowNumber:0 context:nil eventNumber:1 clickCount:1 pressure:1];
    __block NSUInteger begins = 0, ends = 0;
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    id beginObserver = [center addObserverForName:NSMenuDidBeginTrackingNotification
        object:nil queue:nil usingBlock:^(NSNotification *notification) {
            check(notification.object == parent, "begin notification uses root menu");
            check(begins == 0 && ends == 0, "begin is delivered once before end");
            ++begins;
        }];
    id endObserver = [center addObserverForName:NSMenuDidEndTrackingNotification
        object:nil queue:nil usingBlock:^(NSNotification *notification) {
            check(notification.object == parent, "end notification uses root menu");
            check(begins == 1 && ends == 0, "end follows begin exactly once");
            check(view.selectedItemIndex == NSNotFound, "end follows highlight cleanup");
            check(!trackingWindow->acceptsMouseMovedEvents, "end follows mouse state cleanup");
            ++ends;
        }];
    NSTimeInterval start = [NSDate timeIntervalSinceReferenceDate];
    NSMenuItem *selected = nil;
    BOOL raised = NO;
    @try { selected = [view trackForEvent:down]; }
    @catch (NSException *error) {
        if (!throwFromWait)
            @throw;
        raised = [error.name isEqual:@"PomletTrackingException"];
    }
    NSTimeInterval elapsed = [NSDate timeIntervalSinceReferenceDate] - start;
    [timer invalidate];
    [center removeObserver:beginObserver];
    [center removeObserver:endObserver];
    check(begins == 1 && ends == 1, "tracking notifications pair on cancellation and exception");
    check(throwFromWait ? raised : cancelled && selected == nil,
          "tracking exits without selecting an enabled item");
    check(elapsed < 0.4, "cancellation wakes the event wait");
    check(!trackingWindow->acceptsMouseMovedEvents, "tracking restores window mouse state");
    check(view.selectedItemIndex == NSNotFound, "tracking clears highlight");
    [trackingMenu cancelTracking];
    [view release];
    trackingView = nil;
    [trackingWindow release];
    trackingWindow = nil;
    [trackingMenu release];
    trackingMenu = nil;
    [parent release];
}

int main(int argc, char **argv) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Owned fixture"];
        check([menu respondsToSelector:@selector(cancelTracking)], "cancellation API exists");
        while ([NSApp nextEventMatchingMask:NSEventMaskAny untilDate:[NSDate distantPast]
                                    inMode:NSDefaultRunLoopMode dequeue:YES]) {}
        NSEvent *marker = [NSEvent otherEventWithType:NSEventTypeApplicationDefined location:NSZeroPoint
            modifierFlags:0 timestamp:0 windowNumber:0 context:nil subtype:123 data1:0 data2:0];
        [NSApp postEvent:marker atStart:YES];
        [menu cancelTracking];
        [menu cancelTrackingWithoutAnimation];
        NSEvent *next = [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]
                                           inMode:NSDefaultRunLoopMode dequeue:YES];
        check(next.type == NSEventTypeApplicationDefined && next.subtype == 123,
              "inactive cancellation leaves queued input intact");
        if (argc == 2 && strcmp(argv[1], "tracking-loop") == 0) {
            checkActiveLoop(NO, NO);
            checkActiveLoop(YES, NO);
            checkActiveLoop(NO, YES);
        }
        check([NSApp nextEventMatchingMask:NSEventMaskAny untilDate:[NSDate distantPast]
                                   inMode:NSDefaultRunLoopMode dequeue:YES] == nil,
              "cancellation leaves no stray wake events");
        [menu release];
        puts("MENU CANCEL PASS inactive queue and requested tracking-loop checks");
    }
    return 0;
}
