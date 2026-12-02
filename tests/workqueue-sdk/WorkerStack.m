#import <Foundation/Foundation.h>
#import <dispatch/dispatch.h>
#import <mach/mach_time.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <time.h>
#include <assert.h>

struct Sample {
    uint64_t worker;
    uint64_t tick;
    uintptr_t marker;
};
struct Worker {
    uint64_t identifier;
    uintptr_t firstReusableMarker;
    uintptr_t lastMarker;
    intptr_t largestDrop;
    unsigned samples;
};

int main(void) {
    struct Worker workers[32] = {0};
    unsigned workerCount = 0;
    unsigned batches = 0;
    intptr_t maximumDrop = 0;
    dispatch_semaphore_t completed = dispatch_semaphore_create(0);
    __block struct Sample sample;
    dispatch_queue_t queue = dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0);
    for (; batches < 128; ++batches) {
        dispatch_async(queue, ^{
            @autoreleasepool {
                volatile unsigned char stackMarker = 0;
                uint64_t identifier = 0;
                assert(pthread_threadid_np(NULL, &identifier) == 0);
                sample.worker = identifier;
                sample.tick = mach_absolute_time();
                sample.marker = (uintptr_t)&stackMarker;
                assert(![[NSFileManager defaultManager] fileExistsAtPath:@"/private/var/pomlet-tests/pomlet-no-such-file-worker-stack"]);
            }
            dispatch_semaphore_signal(completed);
        });
        assert(dispatch_semaphore_wait(completed, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)) == 0);
        unsigned index = 0;
        for (; index < workerCount; ++index) {
            if (workers[index].identifier == sample.worker) break;
        }
        if (index == workerCount) {
            if (workerCount == 32) {
                fputs("WORKQUEUE STACK INCONCLUSIVE: too many distinct workers\n", stderr);
                return 2;
            }
            workers[workerCount++].identifier = sample.worker;
        }
        struct Worker *worker = &workers[index];
        worker->samples++;
        if (worker->samples == 2) worker->firstReusableMarker = sample.marker;
        intptr_t drop = worker->samples >= 2 ? (intptr_t)worker->firstReusableMarker - (intptr_t)sample.marker : 0;
        intptr_t step = worker->samples >= 2 ? (intptr_t)worker->lastMarker - (intptr_t)sample.marker : 0;
        if (drop > worker->largestDrop) worker->largestDrop = drop;
        if (drop > maximumDrop) maximumDrop = drop;
        worker->lastMarker = sample.marker;
        printf("WORKQUEUE SAMPLE batch=%u worker=%llu tick=%llu stack=0x%llx count=%u step=%lld drop=%lld\n",
               batches, (unsigned long long)sample.worker, (unsigned long long)sample.tick,
               (unsigned long long)sample.marker, worker->samples, (long long)step, (long long)drop);
        fflush(stdout);
        // A bounded delay lets the completed job return and its worker park;
        // no later job has already been queued for that worker to drain.
        struct timespec park = { .tv_sec = 0, .tv_nsec = 10000000 };
        nanosleep(&park, NULL);
        if (maximumDrop > 65536) break;
    }
    unsigned reused = 0;
    for (unsigned index = 0; index < workerCount; ++index) {
        struct Worker *worker = &workers[index];
        if (worker->samples >= 17) reused++;
        printf("WORKQUEUE SUMMARY worker=%llu samples=%u maxDrop=%lld\n",
               (unsigned long long)worker->identifier, worker->samples, (long long)worker->largestDrop);
    }
    dispatch_release(completed);
    if (reused == 0) {
        fputs("WORKQUEUE STACK INCONCLUSIVE: no worker observed repeatedly\n", stderr);
        return 2;
    }
    if (maximumDrop > 256) {
        fprintf(stderr, "WORKQUEUE STACK DRIFT FAIL maxDrop=%lld\n", (long long)maximumDrop);
        return 1;
    }
    puts("WORKQUEUE RECYCLED WORKER STACK STABLE FILE EXISTS PASS");
    return 0;
}
