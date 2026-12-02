#import <AppKit/AppKit.h>
#import <objc/runtime.h>
#include <stdio.h>
#include <stdlib.h>

static NSMenu *menu;
static void check(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "MENU STICKY CLICK FAIL %s\n", message);
        exit(35);
    }
}

@interface NSView (MenuClickFixture)
- (NSMenuItem *)trackForEvent:(NSEvent *)event;
@end

// Supply deterministic item geometry; tracking and the application queue are real.
@interface ClickSurface : NSView
@end
@implementation ClickSurface
- (NSMenu *)menu { return menu; }
- (NSScreen *)_screenForPoint:(NSPoint)point { return nil; }
- (NSUInteger)itemIndexAtPoint:(NSPoint)point rect:(NSRect *)rect {
    NSUInteger index = point.y < 30 ? 0 : 1;
    *rect = NSMakeRect(0, index * 30, 200, 30);
    return index;
}
- (id)viewAtSelectedIndexPositionOnScreen:(NSScreen *)screen { return nil; }
- (void)setNeedsDisplay:(BOOL)value {}
@end

static NSEvent *click(NSWindow *window, NSEventType type, CGFloat y, NSTimeInterval time) {
    return [NSEvent mouseEventWithType:type location:NSMakePoint(10, y)
        modifierFlags:0 timestamp:time windowNumber:window.windowNumber context:nil
        eventNumber:1 clickCount:1 pressure:1];
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        Class base = NSClassFromString(@"NSMenuView");
        check(base != Nil, "Darling menu view exists");
        Class surface = objc_allocateClassPair(base, "PomletStickyClickSurface", 0);
        unsigned count = 0;
        Method *methods = class_copyMethodList([ClickSurface class], &count);
        for (unsigned i = 0; i < count; ++i)
            class_addMethod(surface, method_getName(methods[i]), method_getImplementation(methods[i]), method_getTypeEncoding(methods[i]));
        free(methods);
        objc_registerClassPair(surface);
        menu = [[NSMenu alloc] initWithTitle:@"Owned menu"];
        menu.autoenablesItems = NO;
        NSMenuItem *first = [menu addItemWithTitle:@"First" action:NULL keyEquivalent:@""];
        NSMenuItem *second = [menu addItemWithTitle:@"Open" action:NULL keyEquivalent:@""];
        first.enabled = second.enabled = YES;
        NSView *view = [[surface alloc] initWithFrame:NSMakeRect(0, 0, 200, 60)];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:view.frame
            styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
        window.releasedWhenClosed = NO;
        window.contentView = view;
        NSEvent *down = click(window, NSEventTypeLeftMouseDown, 10, 0);
        check(down.window == window, "events identify the unshown menu window");
        [NSApp postEvent:click(window, NSEventTypeLeftMouseUp, 10, 0.1) atStart:NO];
        [NSApp postEvent:click(window, NSEventTypeLeftMouseDown, 40, 1) atStart:NO];
        [NSApp postEvent:click(window, NSEventTypeLeftMouseUp, 40, 1.1) atStart:NO];
        NSTimer *timeout = [NSTimer timerWithTimeInterval:0.5 repeats:NO block:^(NSTimer *timer) {
            [menu cancelTracking];
        }];
        [[NSRunLoop currentRunLoop] addTimer:timeout forMode:NSEventTrackingRunLoopMode];
        NSMenuItem *selected = [view trackForEvent:down];
        [timeout invalidate];
        check(selected == second, "second press selects the item before its release");
        check([NSApp nextEventMatchingMask:NSEventMaskLeftMouseDown untilDate:[NSDate distantPast]
            inMode:NSEventTrackingRunLoopMode dequeue:YES] == nil, "menu consumes its second press");
        [window close];
        [window release];
        [view release];
        [menu release];
        menu = nil;
        puts("MENU STICKY CLICK PASS second press selects current item without motion events");
    }
    return 0;
}
