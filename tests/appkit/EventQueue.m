#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

static unsigned displayPasses;

@interface QueueApplication : NSApplication
@end
@implementation QueueApplication
- (void)_displayAllWindowsIfNeeded { displayPasses++; }
@end

static NSEvent *keyEvent(unsigned short code);
static unsigned timerCalls;

@interface EventQueueTimerTarget : NSObject
- (void)fire:(id)sender;
@end
@implementation EventQueueTimerTarget
- (void)fire:(id)sender {
    timerCalls++;
    [NSApp postEvent:keyEvent(16) atStart:NO];
}
@end

static NSEvent *poll(NSApplication *app, NSEventMask mask, BOOL dequeue) {
    return [app nextEventMatchingMask:mask untilDate:[NSDate distantPast]
                              inMode:NSDefaultRunLoopMode dequeue:dequeue];
}

static void assertKey(NSEvent *event, unsigned short code) {
    assert(event != nil);
    assert(event.type == NSEventTypeKeyDown);
    assert(event.keyCode == code);
}

static NSEvent *keyEvent(unsigned short code) {
    return [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint
                     modifierFlags:0 timestamp:0 windowNumber:0 context:nil
                        characters:@"q" charactersIgnoringModifiers:@"q"
                         isARepeat:NO keyCode:code];
}

int main(void) {
    @autoreleasepool {
        NSApplication *app = [QueueApplication sharedApplication];
        [app postEvent:keyEvent(11) atStart:NO];
        assertKey(poll(app, NSEventMaskKeyDown, YES), 11);
        fprintf(stderr, "display passes before queued input=%u\n", displayPasses);
        assert(displayPasses == 0);
        assert(poll(app, NSEventMaskKeyDown, YES) == nil);
        assert(displayPasses > 0);

        NSEvent *first = keyEvent(12);
        [app postEvent:first atStart:YES];
        NSEvent *unmatched = poll(app, NSEventMaskLeftMouseDown, YES);
        fprintf(stderr, "unmatched_type=%ld\n", unmatched ? (long)unmatched.type : -1L);
        assert(unmatched != first);
        assertKey(poll(app, NSEventMaskKeyDown, NO), 12);
        assertKey(poll(app, NSEventMaskKeyDown, NO), 12);
        assertKey(poll(app, NSEventMaskKeyDown, YES), 12);

        NSEvent *second = keyEvent(13);
        NSEvent *third = keyEvent(14);
        NSEvent *mouse = [NSEvent mouseEventWithType:NSEventTypeLeftMouseDown
                location:NSZeroPoint modifierFlags:0 timestamp:0 windowNumber:0
                context:nil eventNumber:1 clickCount:1 pressure:1];
        [app postEvent:second atStart:NO];
        [app postEvent:mouse atStart:NO];
        [app postEvent:third atStart:NO];
        assert(poll(app, NSEventMaskLeftMouseDown, NO).type == NSEventTypeLeftMouseDown);
        assertKey(poll(app, NSEventMaskKeyDown, YES), 13);
        assertKey(poll(app, NSEventMaskKeyDown, YES), 14);
        assert(poll(app, NSEventMaskLeftMouseDown, YES).type == NSEventTypeLeftMouseDown);

        EventQueueTimerTarget *target = [EventQueueTimerTarget new];
        [target performSelector:@selector(fire:) withObject:nil afterDelay:0];
        [app postEvent:keyEvent(15) atStart:NO];
        assertKey(poll(app, NSEventMaskKeyDown, YES), 15);
        fprintf(stderr, "ready timer calls before queued event delivery=%u\n", timerCalls);
        assert(timerCalls == 0);
        [NSObject cancelPreviousPerformRequestsWithTarget:target];

        [target performSelector:@selector(fire:) withObject:nil afterDelay:0];
        NSEvent *fromTimer = [app nextEventMatchingMask:NSEventMaskKeyDown
                untilDate:[NSDate dateWithTimeIntervalSinceNow:1]
                inMode:NSDefaultRunLoopMode dequeue:YES];
        assertKey(fromTimer, 16);
        assert(timerCalls == 1);
        [target release];
        puts("EventQueue retained-unmatched peek FIFO immediate-delivery PASS");
    }
    return 0;
}
