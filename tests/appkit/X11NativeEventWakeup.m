#import <AppKit/AppKit.h>
#include <X11/Xlib.h>
#include <assert.h>
#include <dlfcn.h>
#include <stdio.h>

@interface NSObject (OwnedNativeWakeup)
+ (id)currentDisplay;
- (id)platformWindow;
- (unsigned long)windowHandle;
- (NSEvent *)nextEventMatchingMask:(NSEventMask)mask untilDate:(NSDate *)date
                          inMode:(NSString *)mode dequeue:(BOOL)dequeue;
@end

// Already queued events only: a past date returns without waiting.
static NSEvent *nextQueuedEvent(void) {
    return [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:[NSDate distantPast]
                                 inMode:NSDefaultRunLoopMode dequeue:YES];
}

@interface OwnedWakeDisplay : NSObject
- (Display *)display;
@end

static unsigned exposes, fallbackCalls;

@interface NativeWakeWindow : NSWindow
@end
@implementation NativeWakeWindow
- (void)platformWindowExposed:(id)window inRect:(NSRect)rect { exposes++; }
@end

@interface NativeWakeSender : NSObject {
@public
    Display *connection;
    Window handle;
}
- (void)expose:(NSTimer *)timer;
- (void)fallback:(NSTimer *)timer;
@end
@implementation NativeWakeSender
- (void)expose:(NSTimer *)timer {
    Status (*send)(Display *, Window, Bool, long, XEvent *) = dlsym(RTLD_DEFAULT, "XSendEvent");
    int (*flush)(Display *) = dlsym(RTLD_DEFAULT, "XFlush");
    assert(send && flush);
    XEvent event = {0};
    event.xexpose.type = Expose;
    event.xexpose.display = connection;
    event.xexpose.window = handle;
    event.xexpose.width = event.xexpose.height = 64;
    assert(send(connection, handle, False, ExposureMask, &event));
    flush(connection);
}
- (void)fallback:(NSTimer *)timer {
    fallbackCalls++;
    NSEvent *event = [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint
        modifierFlags:0 timestamp:0 windowNumber:0 context:nil characters:@"q"
        charactersIgnoringModifiers:@"q" isARepeat:NO keyCode:99];
    [NSApp postEvent:event atStart:NO];
}
@end

int main(void) { @autoreleasepool {
    [NSApplication sharedApplication];
    id backend = [NSClassFromString(@"X11Display") currentDisplay];
    NativeWakeWindow *window = [[NativeWakeWindow alloc]
        initWithContentRect:NSMakeRect(0, 0, 64, 64) styleMask:0
        backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed = NO;
    NativeWakeSender *sender = [NativeWakeSender new];
    sender->connection = [(OwnedWakeDisplay *)backend display];
    sender->handle = [[window platformWindow] windowHandle];
    assert(sender->connection && sender->handle);

    int (*sync)(Display *, Bool) = dlsym(RTLD_DEFAULT, "XSync");
    assert(sync);
    sync(sender->connection, False);
    while (nextQueuedEvent()) {}

    NSString *mode = @"PomletOwnedNativeWakeup";
    NSTimer *expose = [NSTimer timerWithTimeInterval:0.05 target:sender
        selector:@selector(expose:) userInfo:nil repeats:NO];
    NSTimer *fallback = [NSTimer timerWithTimeInterval:1 target:sender
        selector:@selector(fallback:) userInfo:nil repeats:NO];
    [[NSRunLoop currentRunLoop] addTimer:expose forMode:mode];
    [[NSRunLoop currentRunLoop] addTimer:fallback forMode:mode];
    NSTimeInterval start = [NSDate timeIntervalSinceReferenceDate];
    [backend nextEventMatchingMask:NSEventMaskAny
        untilDate:[NSDate dateWithTimeIntervalSinceNow:2] inMode:mode dequeue:YES];
    NSTimeInterval elapsed = [NSDate timeIntervalSinceReferenceDate] - start;
    [expose invalidate];
    [fallback invalidate];
    fprintf(stderr, "native expose=%u fallback=%u elapsed=%.3f\n", exposes, fallbackCalls, elapsed);
    assert(exposes == 1 && fallbackCalls == 0 && elapsed < 0.75);

    start = [NSDate timeIntervalSinceReferenceDate];
    [backend nextEventMatchingMask:NSEventMaskAny
        untilDate:[NSDate dateWithTimeIntervalSinceNow:0.15] inMode:mode dequeue:YES];
    elapsed = [NSDate timeIntervalSinceReferenceDate] - start;
    fprintf(stderr, "idle wait elapsed=%.3f\n", elapsed);
    assert(elapsed >= 0.12);
    [window close];
    [window release];
    [sender release];
    puts("PASS X11 native expose wakes AppKit without input; idle polling stays asleep");
} }
