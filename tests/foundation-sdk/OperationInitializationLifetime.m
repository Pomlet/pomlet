#ifdef POMLET_OWNED_PROVIDER
#define NSOperation PomletOwnedOperation
#define NSOperationQueue PomletOwnedOperationQueue
#define NSInvocationOperation PomletOwnedInvocationOperation
#define NSBlockOperation PomletOwnedBlockOperation
#endif
#import <Foundation/Foundation.h>
#import <dispatch/dispatch.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>
#include <stdatomic.h>

static _Atomic unsigned destroyed;
static _Atomic unsigned invoked;
static dispatch_semaphore_t deallocated;

@interface LifetimeOperation : NSOperation
@end
@implementation LifetimeOperation
- (void)main { atomic_fetch_add(&invoked, 1); }
- (void)dealloc {
    atomic_fetch_add(&destroyed, 1);
    if (deallocated != NULL) { dispatch_semaphore_signal(deallocated); }
    [super dealloc];
}
@end

@interface LifetimeTarget : NSObject
- (void)invoke:(id)object;
@end
@implementation LifetimeTarget
- (void)invoke:(id)object { atomic_fetch_add(&invoked, 1); }
@end

int main(int argc, const char **argv) {
    setbuf(stdout, NULL);
    @autoreleasepool {
        if (argc == 1 || strcmp(argv[1], "raw") == 0) {
            puts("OPERATION RAW ALLOC RELEASE BEGIN");
            [[NSOperation alloc] release];
            [[LifetimeOperation alloc] release];
            assert(atomic_load(&destroyed) == 1);
            puts("OPERATION RAW ALLOC RELEASE PASS");
        }

        if (argc == 1 || strcmp(argv[1], "invalid") == 0) {
            puts("OPERATION INVALID SELECTOR BEGIN");
            LifetimeTarget *target = [[LifetimeTarget alloc] init];
            @try {
                NSInvocationOperation *operation = [[NSInvocationOperation alloc]
                    initWithTarget:target selector:NSSelectorFromString(@"missingOptionalCallback:") object:nil];
                assert(operation == nil);
                puts("OPERATION INVALID SELECTOR NIL PASS");
            } @catch (NSException *exception) {
#ifdef POMLET_NATIVE
                assert([exception.name isEqualToString:NSInvalidArgumentException]);
                puts("OPERATION INVALID SELECTOR NATIVE INVALID ARGUMENT EXCEPTION");
#else
                @throw;
#endif
            }
            [target release];
        }

        if (argc == 1 || strcmp(argv[1], "initialized") == 0) {
            deallocated = dispatch_semaphore_create(0);
            atomic_store(&destroyed, 0);
            atomic_store(&invoked, 0);
            LifetimeOperation *operation = [[LifetimeOperation alloc] init];
            [operation start];
            assert(operation.isFinished && !operation.isExecuting);
            assert(atomic_load(&invoked) == 1);
            [operation release];
            assert(dispatch_semaphore_wait(deallocated, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)) == 0);
            assert(atomic_load(&destroyed) == 1);
            puts("OPERATION INITIALIZED START LIFETIME PASS");

            @autoreleasepool {
                NSOperationQueue *queue = [[NSOperationQueue alloc] init];
                queue.maxConcurrentOperationCount = 1;
                LifetimeOperation *queued = [[LifetimeOperation alloc] init];
                [queue addOperation:queued];
                [queue waitUntilAllOperationsAreFinished];
                assert(queued.isFinished && !queued.isExecuting);
                assert(atomic_load(&invoked) == 2);
                [queued release];
                [queue release];
            }
            assert(dispatch_semaphore_wait(deallocated, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)) == 0);
            assert(atomic_load(&destroyed) == 2);
            dispatch_release(deallocated);
            deallocated = NULL;
            puts("OPERATION QUEUED START LIFETIME PASS");
        }
    }
    return 0;
}
