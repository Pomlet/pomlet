#import <AppKit/AppKit.h>
#import <CoreFoundation/CoreFoundation.h>
#import <dispatch/dispatch.h>
#import <objc/runtime.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

static unsigned posts;
static NSInteger windowNumber;

typedef struct {
    unsigned short code;
    NSRunLoopMode nestedMode;
} PostContext;

static void waitForKey(NSRunLoopMode mode, unsigned short code, NSRunLoopMode nestedMode);

static void postKey(CFRunLoopTimerRef timer, void *info) {
    (void) timer;
    PostContext *context = info;
    assert([NSThread isMainThread]);

    if (context->nestedMode)
        waitForKey(context->nestedMode, 20, nil);

    NSEvent *event = [NSEvent keyEventWithType:NSEventTypeKeyDown
            location:NSZeroPoint modifierFlags:0 timestamp:0
            windowNumber:windowNumber context:nil characters:@"q"
            charactersIgnoringModifiers:@"q" isARepeat:NO keyCode:context->code];
    ++posts;
    [NSApp postEvent:event atStart:NO];
}

static void waitForKey(NSRunLoopMode mode, unsigned short code, NSRunLoopMode nestedMode) {
    PostContext postContext = {code, nestedMode};
    unsigned before = posts;
    CFRunLoopTimerContext context = {.version = 0, .info = &postContext};
    CFRunLoopTimerRef timer = CFRunLoopTimerCreate(kCFAllocatorDefault,
            CFAbsoluteTimeGetCurrent() + 0.05, 0, 0, 0, postKey, &context);
    assert(timer);
    CFRunLoopAddTimer(CFRunLoopGetCurrent(), timer, (CFStringRef) mode);

    CFAbsoluteTime start = CFAbsoluteTimeGetCurrent();
    NSEvent *event = [NSApp nextEventMatchingMask:NSEventMaskKeyDown
            untilDate:[NSDate distantFuture] inMode:mode dequeue:YES];
    CFTimeInterval elapsed = CFAbsoluteTimeGetCurrent() - start;

    CFRunLoopTimerInvalidate(timer);
    CFRelease(timer);
    assert(posts == before + (nestedMode ? 2 : 1));
    assert(event && event.type == NSEventTypeKeyDown && event.keyCode == code);
    assert(elapsed >= 0.02 && elapsed < 2);
}

@interface NSObject (PomletDisplayControl)
+ (id) currentDisplay;
@end

static CFTypeRef displayResource(id display, const char *name) {
    Ivar ivar = class_getInstanceVariable(object_getClass(display), name);
    assert(ivar != NULL);

    CFTypeRef result;
    memcpy(&result, (const char *) display + ivar_getOffset(ivar), sizeof(result));
    assert(result != NULL);
    return result;
}

static void checkOwnedResources(void) {
    Class displayClass = NSClassFromString(@"X11Display");
    assert(displayClass != Nil);
    id display = [displayClass currentDisplay];
    CFRunLoopSourceRef source = (CFRunLoopSourceRef) displayResource(display, "_eventSource");
    CFRunLoopTimerRef timer = (CFRunLoopTimerRef) displayResource(display, "_eventTimer");
    CFRunLoopRef runLoop = CFRunLoopGetCurrent();
    assert(CFRunLoopContainsSource(runLoop, source, kCFRunLoopDefaultMode));
    assert(CFRunLoopContainsTimer(runLoop, timer, kCFRunLoopDefaultMode));
    assert(!CFRunLoopContainsSource(runLoop, source, CFSTR("PomletEventWakeControlMode")));
    assert(!CFRunLoopContainsTimer(runLoop, timer, CFSTR("PomletEventWakeControlMode")));

    id temporary = [[displayClass alloc] init];
    assert(temporary != nil);
    source = (CFRunLoopSourceRef) CFRetain(displayResource(temporary, "_eventSource"));
    timer = (CFRunLoopTimerRef) CFRetain(displayResource(temporary, "_eventTimer"));
    [temporary release];
    assert(!CFRunLoopSourceIsValid(source));
    assert(!CFRunLoopTimerIsValid(timer));
    CFRelease(source);
    CFRelease(timer);
}

int main(int argc, char **argv) {

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC),
            dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
                fputs("EventWake watchdog timeout\n", stderr);
                _exit(2);
            });

    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 80, 60)
                styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:YES];
        windowNumber = window.windowNumber;
        assert(!window.visible);

        waitForKey(NSDefaultRunLoopMode, 12, nil);
        waitForKey(NSDefaultRunLoopMode, 13, nil);
        waitForKey(@"PomletEventWakeControlMode", 14, nil);
        waitForKey(@"PomletEventWakeControlMode", 16, @"PomletEventWakeControlMode");
        waitForKey(NSDefaultRunLoopMode, 17, @"PomletEventWakeControlMode");
        waitForKey(NSDefaultRunLoopMode, 15, nil);

        CFAbsoluteTime start = CFAbsoluteTimeGetCurrent();
        NSEvent *empty = [NSApp nextEventMatchingMask:NSEventMaskKeyDown
                untilDate:[NSDate dateWithTimeIntervalSinceNow:0.06]
                inMode:NSDefaultRunLoopMode dequeue:YES];
        assert(empty == nil);
        assert(CFAbsoluteTimeGetCurrent() - start >= 0.03);
        assert(!window.visible);
        [window release];

        if (argc == 2 && strcmp(argv[1], "--darling-owned") == 0)
            checkOwnedResources();

        puts("EventWake delayed default custom repeat nested drained PASS");
    }

    return 0;
}
