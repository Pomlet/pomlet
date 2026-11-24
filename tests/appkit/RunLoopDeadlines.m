#import <AppKit/AppKit.h>
#import <CoreFoundation/CoreFoundation.h>
#import <mach/mach_time.h>
#import <math.h>
#import <stdio.h>
#import <stdlib.h>

static int callbacks;

static double monotonicSeconds(void)
{
    mach_timebase_info_data_t timebase;
    mach_timebase_info(&timebase);
    return (double)mach_absolute_time() * timebase.numer / timebase.denom * 1e-9;
}

static void verify(const char *label, double elapsed, double minimum, int expected)
{
    printf("%s seconds=%.6f callbacks=%d\n", label, elapsed, callbacks);
    if (elapsed < minimum || elapsed > 0.3 || callbacks != expected)
    {
        fprintf(stderr, "RUN LOOP FAIL: %s\n", label);
        abort();
    }
}

static void sourceCallback(void *context)
{
    ++callbacks;
}

static void timerCallback(CFRunLoopTimerRef timer, void *context)
{
    ++callbacks;
    if (context != NULL)
    {
        CFRunLoopStop(CFRunLoopGetCurrent());
    }
}

@interface TimerTarget : NSObject
- (void)fire:(NSTimer *)timer;
@end

@implementation TimerTarget
- (void)fire:(NSTimer *)timer
{
    ++callbacks;
}
@end

static void runTimerCase(const char *label, CFTimeInterval duration,
                         BOOL stop, BOOL cancel)
{
    CFRunLoopTimerContext context = {0};
    context.info = stop ? (void *)1 : NULL;
    CFRunLoopTimerRef timer = CFRunLoopTimerCreate(NULL,
            CFAbsoluteTimeGetCurrent() + 0.01, 0, 0, 0,
            timerCallback, &context);
    CFRunLoopAddTimer(CFRunLoopGetCurrent(), timer, kCFRunLoopDefaultMode);
    if (cancel)
    {
        CFRunLoopTimerInvalidate(timer);
    }

    callbacks = 0;
    double start = monotonicSeconds();
    SInt32 result = CFRunLoopRunInMode(kCFRunLoopDefaultMode, duration, false);
    verify(label, monotonicSeconds() - start, stop ? 0 : 0.02, cancel ? 0 : 1);
    if (result != (stop ? kCFRunLoopRunStopped : kCFRunLoopRunTimedOut))
    {
        fprintf(stderr, "RUN LOOP FAIL: %s result=%d\n", label, result);
        abort();
    }

    CFRelease(timer);
}

int main(void)
{
    @autoreleasepool
    {
        setbuf(stdout, NULL);
        [NSApplication sharedApplication];

        // Keep the mode nonempty so a finite wait must reach its deadline.
        CFRunLoopSourceContext context = {0};
        context.perform = sourceCallback;
        CFRunLoopSourceRef source = CFRunLoopSourceCreate(NULL, 0, &context);
        CFRunLoopAddSource(CFRunLoopGetCurrent(), source, kCFRunLoopDefaultMode);

        callbacks = 0;
        double start = monotonicSeconds();
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.03]];
        verify("NS DEADLINE", monotonicSeconds() - start, 0.02, 0);

        runTimerCase("CF TIMER", 0.03, NO, NO);

        callbacks = 0;
        CFRunLoopSourceSignal(source);
        start = monotonicSeconds();
        SInt32 result = CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.03, false);
        verify("POSTED SOURCE", monotonicSeconds() - start, 0.02, 1);
        if (result != kCFRunLoopRunTimedOut)
        {
            abort();
        }

        runTimerCase("SECOND CF TIMER", 0.03, NO, NO);
        runTimerCase("HUGE STOP", 1e30, YES, NO);
        runTimerCase("INFINITE STOP", INFINITY, YES, NO);
        runTimerCase("CANCEL TIMER", 0.03, NO, YES);

        callbacks = 0;
        TimerTarget *target = [TimerTarget new];
        [NSTimer scheduledTimerWithTimeInterval:0.01 target:target
                                      selector:@selector(fire:) userInfo:nil repeats:NO];
        start = monotonicSeconds();
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.03]];
        verify("NS TIMER", monotonicSeconds() - start, 0.02, 1);
        [target release];

        CFRunLoopRemoveSource(CFRunLoopGetCurrent(), source, kCFRunLoopDefaultMode);
        CFRelease(source);
        puts("RUN LOOP DEADLINES PASS");
    }
    return 0;
}
