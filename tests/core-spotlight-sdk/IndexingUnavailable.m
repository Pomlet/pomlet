#import <Foundation/Foundation.h>
#ifdef ORIEL_OWNED_PROVIDER
#import "../../src/frameworks/CoreSpotlightRuntime/src/CoreSpotlightRuntime.m"
#else
#import <CoreSpotlight/CoreSpotlight.h>
#endif
#import <objc/runtime.h>
#include <assert.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdio.h>

#ifdef ORIEL_DARLING
static atomic_uint callbackCount;
static dispatch_semaphore_t captureReleased;

@interface CompletionCaptureProbe : NSObject @end
@implementation CompletionCaptureProbe
- (NSUInteger)value { return 42; }
- (void)dealloc {
    dispatch_semaphore_signal(captureReleased);
    [super dealloc];
}
@end
#endif

int main(void) {
    @autoreleasepool {
        assert([CSIndexErrorDomain isKindOfClass:[NSString class]]);
        assert([CSIndexErrorDomain isEqualToString:@"CSIndexErrorDomain"]);
        assert(CSIndexErrorCodeIndexingUnsupported == -1005);
#ifdef ORIEL_DARLING
        dispatch_semaphore_t permit = dispatch_semaphore_create(0);
        dispatch_semaphore_t completed = dispatch_semaphore_create(0);
        captureReleased = dispatch_semaphore_create(0);
        pthread_t callerThread = pthread_self();
        __block NSError *savedError = nil;
        id weakIndex = nil;
        @autoreleasepool {
            CSSearchableIndex *index = [[CSSearchableIndex alloc] initWithName:@"oriel-unavailable-test"];
            objc_storeWeak(&weakIndex, index);
            CompletionCaptureProbe *capture = [[[CompletionCaptureProbe alloc] init] autorelease];
            [index indexSearchableItems:@[] completionHandler:nil];
            [index indexSearchableItems:@[] completionHandler:^(NSError *error) {
                assert(!pthread_equal(callerThread, pthread_self()));
                dispatch_semaphore_wait(permit, DISPATCH_TIME_FOREVER);
                assert([capture value] == 42);
                assert(error != nil && error.code == CSIndexErrorCodeIndexingUnsupported);
                assert([error.domain isEqualToString:CSIndexErrorDomain]);
                assert(atomic_fetch_add(&callbackCount, 1) == 0);
                savedError = [error retain];
                dispatch_semaphore_signal(completed);
            }];
            [index release];
            assert(objc_loadWeak(&weakIndex) == nil);
        }
        // The caller's pool and index are gone before the callback accesses
        // captures. GCD is allowed to enter the callback before caller return.
        assert(atomic_load(&callbackCount) == 0);
        dispatch_semaphore_signal(permit);
        assert(dispatch_semaphore_wait(completed, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)) == 0);
        assert(dispatch_semaphore_wait(captureReleased, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)) == 0);
        assert(atomic_load(&callbackCount) == 1);
        assert(savedError.code == -1005 && [savedError.domain isEqualToString:@"CSIndexErrorDomain"]);
        [savedError release];
        objc_storeWeak(&weakIndex, nil);
        dispatch_release(permit);
        dispatch_release(completed);
        dispatch_release(captureReleased);
        puts("CORE SPOTLIGHT ASYNC UNSUPPORTED EXACT ONCE CAPTURE POOL INDEX RELEASE PASS");
#else
        // Genuine Mac controls only read SDK error metadata; no indexing call.
        puts("CORE SPOTLIGHT NATIVE ERROR DOMAIN READ ONLY PASS");
#endif
    }
    return 0;
}
