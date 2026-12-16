#import <AppKit/AppKit.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

// Work handed to a main thread that sleeps waiting for events must run promptly, whether it arrives through the
// main dispatch queue, -performSelectorOnMainThread: or a run loop perform queued while the main thread is busy.
static dispatch_semaphore_t ran;
static double worst;

static double now(void)
{
    return [NSDate timeIntervalSinceReferenceDate];
}

@interface Waker : NSObject
@end
@implementation Waker
- (void)ping:(NSNumber *)start
{
    double latency = now() - [start doubleValue];
    if (latency > worst)
        worst = latency;
    dispatch_semaphore_signal(ran);
}
@end

static void sender(BOOL useEvents)
{
    Waker *waker = [[Waker alloc] init];
    for (int i = 0; i < 1500; i++) {
        usleep(arc4random_uniform(3000));
        NSNumber *start = [NSNumber numberWithDouble:now()];
        if (i % 3 == 1)
            dispatch_async(dispatch_get_main_queue(), ^{
                [waker ping:start];
            });
        else if (i % 3 == 2)
            dispatch_async(dispatch_get_main_queue(), ^{
                [[NSRunLoop currentRunLoop] performSelector:@selector(ping:) target:waker argument:start order:0
                                                      modes:@[NSDefaultRunLoopMode]];
            });
        else
            [waker performSelectorOnMainThread:@selector(ping:) withObject:start waitUntilDone:NO];
        if (dispatch_semaphore_wait(ran, dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC)) != 0) {
            printf("FAIL %s: main thread missed work %d (%s) for 3 s\n", useEvents ? "event wait" : "run loop",
                   i, (const char *[]){"performSelectorOnMainThread", "dispatch_async", "ordered perform"}[i % 3]);
            exit(1);
        }
    }
    printf("%s: worst latency %.3f s\n", useEvents ? "event wait" : "run loop", worst);
    exit(worst < 0.5 ? 0 : 1);
}

int main(int argc, char **argv)
{
    @autoreleasepool {
        BOOL useEvents = argc < 2;
        ran = dispatch_semaphore_create(0);
        [NSApplication sharedApplication];
        [NSThread detachNewThreadWithBlock:^{
            sender(useEvents);
        }];
        if (!useEvents)
            for (;;)
                [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate distantFuture]];
        for (;;)
            [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:[NSDate distantFuture] inMode:NSDefaultRunLoopMode
                                 dequeue:YES];
    }
}
