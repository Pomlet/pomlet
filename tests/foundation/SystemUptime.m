#import <Foundation/Foundation.h>
#include <mach/mach_time.h>
#include <assert.h>
#include <math.h>
#include <stdio.h>

static double machSeconds(mach_timebase_info_data_t timebase) {
    return (double)mach_absolute_time() * timebase.numer / timebase.denom / 1e9;
}

int main(void) {
    @autoreleasepool {
        mach_timebase_info_data_t timebase;
        assert(mach_timebase_info(&timebase) == KERN_SUCCESS);
        assert(timebase.denom != 0);

        for (NSUInteger index = 0; index < 3; index++) {
            double before = machSeconds(timebase);
            double uptime = NSProcessInfo.processInfo.systemUptime;
            double after = machSeconds(timebase);
            printf("UPTIME CLOCK index=%lu before=%.9f uptime=%.9f after=%.9f\n",
                   (unsigned long)index, before, uptime, after);
            fflush(stdout);
            assert(isfinite(uptime) && uptime >= 0);
            assert(after >= before);
            assert(uptime >= before - 1e-6 && uptime <= after + 1e-6);
        }

        puts("UPTIME CLOCK PASS samples=3");
    }
    return 0;
}
