#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#include <stdio.h>

static unsigned idlePhase;

@interface CancellingObserver : NSObject {
    NSNotificationQueue *_queue;
    unsigned _deliveries;
    unsigned _requeueRemaining;
    unsigned _lastPhase;
    BOOL _cancelCurrent;
    BOOL _trackPhase;
    BOOL _samePhase;
}
@property(assign) NSNotificationQueue *queue;
@property(readonly) unsigned deliveries;
@property unsigned requeueRemaining;
@property BOOL cancelCurrent;
@property BOOL trackPhase;
@property(readonly) BOOL samePhase;
- (void)receive:(NSNotification *)notification;
@end

@implementation CancellingObserver
@synthesize queue = _queue, deliveries = _deliveries;
@synthesize requeueRemaining = _requeueRemaining, cancelCurrent = _cancelCurrent;
@synthesize trackPhase = _trackPhase, samePhase = _samePhase;
- (void)receive:(NSNotification *)notification
{
    ++_deliveries;
    if (_trackPhase) {
        _samePhase |= _lastPhase == idlePhase;
        _lastPhase = idlePhase;
    }
    if (_cancelCurrent)
        [_queue dequeueNotificationsMatching:notification coalesceMask:NSNotificationCoalescingOnName];
    if (_requeueRemaining) {
        --_requeueRemaining;
        [_queue enqueueNotification:notification postingStyle:NSPostWhenIdle
                       coalesceMask:NSNotificationCoalescingOnName forModes:nil];
    }
}
@end

static void keepAlive(void *unused) {}
static void markIdlePhase(CFRunLoopObserverRef observer, CFRunLoopActivity activity, void *unused)
{
    ++idlePhase;
}

int main(void)
{
    setbuf(stdout, NULL);
    @autoreleasepool {
        NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
        NSNotificationQueue *queue = [[NSNotificationQueue alloc] init];
        CancellingObserver *observer = [[CancellingObserver alloc] init];
        observer.queue = queue;
        observer.cancelCurrent = YES;
        [center addObserver:observer selector:@selector(receive:)
                       name:@"PomletQueueReentrancy" object:nil];
        CFRunLoopSourceContext context = { .perform = keepAlive };
        CFRunLoopSourceRef source = CFRunLoopSourceCreate(NULL, 0, &context);
        CFRunLoopAddSource(CFRunLoopGetCurrent(), source, kCFRunLoopDefaultMode);

        for (unsigned style = NSPostWhenIdle; style <= NSPostNow; ++style) {
            unsigned expected = observer.deliveries + 1;
            @try {
                [queue enqueueNotification:[NSNotification notificationWithName:@"PomletQueueReentrancy" object:nil]
                             postingStyle:style coalesceMask:NSNotificationNoCoalescing forModes:nil];
                NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:0.2];
                while (observer.deliveries < expected && [deadline timeIntervalSinceNow] > 0)
                    CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.01, false);
            } @catch (NSException *exception) {
                printf("NOTIFICATION REENTRANCY style=%u exception=%s\n", style, exception.name.UTF8String);
                return 1;
            }
            if (observer.deliveries != expected)
                return 1;
            printf("NOTIFICATION REENTRANCY style=%u pass=1\n", style);
        }

        observer.cancelCurrent = NO;
        observer.trackPhase = YES;
        observer.requeueRemaining = 2;
        unsigned expected = observer.deliveries + 3;
        CFRunLoopObserverRef phaseObserver = CFRunLoopObserverCreate(NULL,
            kCFRunLoopBeforeWaiting, true, -100, markIdlePhase, NULL);
        CFRunLoopAddObserver(CFRunLoopGetCurrent(), phaseObserver, kCFRunLoopDefaultMode);
        [queue enqueueNotification:[NSNotification notificationWithName:@"PomletQueueReentrancy" object:nil]
                     postingStyle:NSPostWhenIdle];
        NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:0.2];
        while (observer.deliveries < expected && [deadline timeIntervalSinceNow] > 0)
            CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.01, false);
        BOOL requeueValid = observer.deliveries == expected && !observer.samePhase;
        printf("NOTIFICATION REQUEUE delivered=%d separateIdlePhases=%d\n",
               observer.deliveries == expected, !observer.samePhase);
        CFRunLoopObserverInvalidate(phaseObserver);
        CFRelease(phaseObserver);

        CFRunLoopSourceInvalidate(source);
        CFRelease(source);
        [center removeObserver:observer];
        [observer release];
        [queue release];
        return requeueValid ? 0 : 1;
    }
}
