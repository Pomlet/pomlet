#include <SystemConfiguration/SystemConfiguration.h>
#include <assert.h>
#include <stdio.h>
#include <netinet/in.h>

struct State {
    unsigned callbacks, retained, released;
    dispatch_semaphore_t done;
    Boolean clearInside;
};

static const void *retainInfo(const void *info) {
    ((struct State *)info)->retained++;
    return info;
}

static void releaseInfo(const void *info) {
    ((struct State *)info)->released++;
}

static void callback(SCNetworkReachabilityRef target, SCNetworkReachabilityFlags flags, void *info) {
    struct State *state = info;
    assert(flags == kSCNetworkReachabilityFlagsReachable);
    SCNetworkReachabilityFlags current = 0;
    assert(SCNetworkReachabilityGetFlags(target, &current) && current == flags);
    state->callbacks++;
    if (state->clearInside) {
        assert(SCNetworkReachabilitySetCallback(target, NULL, NULL));
        assert(state->released == 0);
    }
    if (state->done)
        dispatch_semaphore_signal(state->done);
}

static void setCallback(SCNetworkReachabilityRef target, struct State *state) {
    SCNetworkReachabilityContext context = {0, state, retainInfo, releaseInfo, NULL};
    assert(SCNetworkReachabilitySetCallback(target, callback, &context));
    assert(state->retained == 1 && state->released == 0);
}

int main(void) {
    SCNetworkReachabilityRef target = SCNetworkReachabilityCreateWithName(NULL, "example.invalid");
    assert(target && CFGetTypeID(target) == SCNetworkReachabilityGetTypeID());
    SCNetworkReachabilityFlags flags = 0;
    assert(SCNetworkReachabilityGetFlags(target, &flags));
    assert(flags == kSCNetworkReachabilityFlagsReachable);
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wnonnull"
    assert(!SCNetworkReachabilityGetFlags(target, NULL));
    assert(!SCNetworkReachabilityGetFlags(NULL, &flags));
    assert(!SCNetworkReachabilityCreateWithName(NULL, NULL));
#pragma clang diagnostic pop
    assert(!SCNetworkReachabilityCreateWithName(NULL, ""));
    assert(!SCNetworkReachabilityCreateWithAddressPair(NULL, NULL, NULL));
    CFRelease(target);

    struct sockaddr_in address = {0};
    address.sin_len = sizeof(address);
    address.sin_family = AF_INET;
    target = SCNetworkReachabilityCreateWithAddress(NULL, (struct sockaddr *)&address);
    assert(target);
    dispatch_queue_t queue = dispatch_queue_create("reachability-test", NULL);
    struct State state = {.done = dispatch_semaphore_create(0), .clearInside = true};
    setCallback(target, &state);
    assert(SCNetworkReachabilitySetDispatchQueue(target, queue));
    assert(dispatch_semaphore_wait(state.done, dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC)) == 0);
    dispatch_sync(queue, ^{});
    assert(state.callbacks == 1 && state.released == 1);
    assert(!SCNetworkReachabilitySetDispatchQueue(target, queue));
    assert(SCNetworkReachabilitySetDispatchQueue(target, NULL));
    assert(!SCNetworkReachabilitySetDispatchQueue(target, NULL));
    CFRelease(target);
    dispatch_release(state.done);

    target = SCNetworkReachabilityCreateWithName(NULL, "example.invalid");
    struct State cancelled = {0};
    setCallback(target, &cancelled);
    dispatch_suspend(queue);
    assert(SCNetworkReachabilitySetDispatchQueue(target, queue));
    assert(SCNetworkReachabilitySetDispatchQueue(target, NULL));
    assert(SCNetworkReachabilitySetCallback(target, NULL, NULL));
    CFRelease(target);
    dispatch_resume(queue);
    dispatch_sync(queue, ^{});
    assert(cancelled.callbacks == 0 && cancelled.released == 1);

    target = SCNetworkReachabilityCreateWithName(NULL, "example.invalid");
    struct State loopState = {0};
    setCallback(target, &loopState);
    CFRunLoopRef loop = CFRunLoopGetCurrent();
    CFStringRef modeA = CFSTR("reachability-A"), modeB = CFSTR("reachability-B");
    assert(SCNetworkReachabilityScheduleWithRunLoop(target, loop, modeA));
    assert(SCNetworkReachabilityScheduleWithRunLoop(target, loop, modeB));
    assert(!SCNetworkReachabilitySetDispatchQueue(target, queue));
    assert(SCNetworkReachabilityUnscheduleFromRunLoop(target, loop, modeA));
    CFRunLoopRunInMode(modeA, 0.01, true);
    assert(loopState.callbacks == 0);
    CFRunLoopRunInMode(modeB, 1, true);
    assert(loopState.callbacks == 1);
    assert(SCNetworkReachabilityUnscheduleFromRunLoop(target, loop, modeB));
    assert(!SCNetworkReachabilityUnscheduleFromRunLoop(target, loop, modeB));
    CFRelease(target);
    assert(loopState.released == 1);

    target = SCNetworkReachabilityCreateWithName(NULL, "example.invalid");
    struct State duplicate = {0};
    setCallback(target, &duplicate);
    assert(SCNetworkReachabilityScheduleWithRunLoop(target, loop, modeA));
    assert(SCNetworkReachabilityScheduleWithRunLoop(target, loop, modeA));
    assert(SCNetworkReachabilityUnscheduleFromRunLoop(target, loop, modeA));
    CFRunLoopRunInMode(modeA, 1, true);
    assert(duplicate.callbacks == 1);
    assert(SCNetworkReachabilityUnscheduleFromRunLoop(target, loop, modeA));
    CFRelease(target);
    assert(duplicate.released == 1);

    target = SCNetworkReachabilityCreateWithName(NULL, "example.invalid");
    struct State cancelledLoop = {0};
    setCallback(target, &cancelledLoop);
    assert(SCNetworkReachabilityScheduleWithRunLoop(target, loop, modeA));
    assert(SCNetworkReachabilityUnscheduleFromRunLoop(target, loop, modeA));
    CFRelease(target);
    CFRunLoopRunInMode(modeA, 0.01, true);
    assert(cancelledLoop.callbacks == 0 && cancelledLoop.released == 1);
    dispatch_release(queue);
    puts("REACHABILITY PASS synthetic-online flags, dispatch cancellation, reentrant context and run-loop modes");
    return 0;
}
