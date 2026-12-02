#import <AppKit/AppKit.h>
#import <objc/runtime.h>
#include <stdio.h>

static unsigned callbacks;
static BOOL armed;
static NSWindow *testWindow;
static unsigned failures;

static void verify(BOOL condition, const char *message) {
    printf("%s %s\n", condition ? "PASS" : "FAIL", message);

    if (!condition) {
        ++failures;
    }
}

@interface OffscreenVisibleWindow : NSWindow
@end

@implementation OffscreenVisibleWindow
- (BOOL)isVisible {
    return YES;
}
@end

static void displayHook(id self, SEL command) {
    ++callbacks;

    if (armed) {
        armed = NO;
        [testWindow setViewsNeedDisplay:YES];
    }
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        testWindow = [[OffscreenVisibleWindow alloc] initWithContentRect:NSMakeRect(0, 0, 200, 100)
            styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
        [testWindow setReleasedWhenClosed:NO];

        NSView *frame = [[testWindow contentView] superview];
        if (!frame) {
            fprintf(stderr, "no frame view\n");
            return 20;
        }

        Class hook = objc_allocateClassPair(object_getClass(frame), "PomletWindowDamageFrameHook", 0);
        class_addMethod(hook, @selector(displayIfNeeded), (IMP)displayHook, "v@:");
        objc_registerClassPair(hook);
        Class original = object_setClass(frame, hook);

        // Controlled display callback: this checks window damage bookkeeping, not pixels.
        armed = YES;
        [testWindow setViewsNeedDisplay:YES];
        [testWindow displayIfNeeded];
        printf("HOOK pass=1 callbacks=%u queued=%d windowDirty=%d\n",
            callbacks, !armed, [testWindow viewsNeedDisplay]);
        verify(callbacks == 1 && !armed && [testWindow viewsNeedDisplay],
            "damage queued during display survives the current pass");

        [testWindow displayIfNeeded];
        printf("HOOK pass=2 callbacks=%u queued=%d windowDirty=%d\n",
            callbacks, !armed, [testWindow viewsNeedDisplay]);
        verify(callbacks == 2 && ![testWindow viewsNeedDisplay],
            "next pass consumes queued damage");

        unsigned beforeCleanPass = callbacks;
        [testWindow displayIfNeeded];
        verify(callbacks == beforeCleanPass, "clean window does not display again");

        object_setClass(frame, original);
        [testWindow close];
        [testWindow release];
    }

    return failures ? 21 : 0;
}
