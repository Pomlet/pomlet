#import <Foundation/Foundation.h>
#import <dispatch/dispatch.h>
#import <mach/mach_time.h>
#include <assert.h>
#include <stdio.h>

static double seconds(void)
{
    mach_timebase_info_data_t scale;
    assert(mach_timebase_info(&scale) == 0);
    return (double)mach_absolute_time() * scale.numer / scale.denom / 1e9;
}

int main(void)
{
    @autoreleasepool {
        dispatch_semaphore_t done = dispatch_semaphore_create(0);
        // The same background queue and two-second deadline as an observed application helper.
        dispatch_queue_t queue = dispatch_get_global_queue(QOS_CLASS_BACKGROUND, 0);
        assert(queue != NULL);
        __block double elapsed = 0;
        double start = seconds();
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), queue, ^{
            elapsed = seconds() - start;
            dispatch_semaphore_signal(done);
        });
        assert(dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)) == 0);
        printf("BACKGROUND DISPATCH elapsed=%.6f\n", elapsed);
        assert(elapsed >= 2.0 && elapsed < 5.0);
        dispatch_release(done);
    }
}
