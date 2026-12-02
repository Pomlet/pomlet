// CFLAGS: -framework Foundation -framework CoreSpotlight
// Copyright (C) 2026 Darling developers
//
// Darling's index keeps nothing: a request completes once, on another thread, without an
// error, after the index and the caller's pool are gone. Asserts.
#import <Foundation/Foundation.h>
#import <CoreSpotlight/CoreSpotlight.h>
#import <objc/runtime.h>
#include <assert.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdio.h>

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

int main(void) {
    @autoreleasepool {
        assert([CSIndexErrorDomain isKindOfClass:[NSString class]]);
        assert([CSIndexErrorDomain isEqualToString:@"CSIndexErrorDomain"]);
        assert(CSIndexErrorCodeIndexingUnsupported == -1005);
        assert([CSSearchableIndex isIndexingAvailable]);
        dispatch_semaphore_t permit = dispatch_semaphore_create(0);
        dispatch_semaphore_t completed = dispatch_semaphore_create(0);
        captureReleased = dispatch_semaphore_create(0);
        pthread_t callerThread = pthread_self();
        id weakIndex = nil;
        @autoreleasepool {
            CSSearchableIndex *index = [[CSSearchableIndex alloc] initWithName:@"pomlet-requests-test"];
            objc_storeWeak(&weakIndex, index);
            CompletionCaptureProbe *capture = [[[CompletionCaptureProbe alloc] init] autorelease];
            [index indexSearchableItems:@[] completionHandler:nil];
            [index indexSearchableItems:@[] completionHandler:^(NSError *error) {
                assert(!pthread_equal(callerThread, pthread_self()));
                dispatch_semaphore_wait(permit, DISPATCH_TIME_FOREVER);
                assert([capture value] == 42);
                assert(error == nil);
                assert(atomic_fetch_add(&callbackCount, 1) == 0);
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
        objc_storeWeak(&weakIndex, nil);
        dispatch_release(permit);
        dispatch_release(completed);
        dispatch_release(captureReleased);
        dispatch_semaphore_t deleted = dispatch_semaphore_create(0);
        CSSearchableIndex *index = [CSSearchableIndex defaultSearchableIndex];
        void (^deletedHandler)(NSError *) = ^(NSError *error) {
            assert(error == nil);
            dispatch_semaphore_signal(deleted);
        };
        [index deleteSearchableItemsWithIdentifiers:@[@"a"] completionHandler:deletedHandler];
        [index deleteSearchableItemsWithDomainIdentifiers:@[@"d"] completionHandler:deletedHandler];
        [index deleteAllSearchableItemsWithCompletionHandler:deletedHandler];
        for (int i = 0; i < 3; i++) {
            assert(dispatch_semaphore_wait(deleted, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)) == 0);
        }
        dispatch_release(deleted);
        puts("CORE SPOTLIGHT ASYNC EXACT ONCE CAPTURE POOL INDEX RELEASE PASS");
    }
    return 0;
}
