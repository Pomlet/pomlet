#ifdef POMLET_OWNED_PROVIDER
#define NSNotificationCenter PomletOwnedNotificationCenter
#define NSNotification PomletOwnedNotification
#endif
#import <Foundation/Foundation.h>
#import <dispatch/dispatch.h>
#include <assert.h>
#include <stdio.h>
#include <stdatomic.h>
static _Atomic unsigned delivered, destroyed;
@interface QueueCapture : NSObject
- (void)touch;
@end
@implementation QueueCapture
- (void)touch { atomic_fetch_add(&delivered, 1); }
- (void)dealloc { atomic_fetch_add(&destroyed, 1); [super dealloc]; }
@end
int main(void) {
    @autoreleasepool {
        NSNotificationCenter *center = [[NSNotificationCenter alloc] init];
        NSOperationQueue *queue = [[NSOperationQueue alloc] init];
        queue.maxConcurrentOperationCount = 1;
        dispatch_semaphore_t started = dispatch_semaphore_create(0);
        dispatch_semaphore_t proceed = dispatch_semaphore_create(0);
        [queue addOperationWithBlock:^{
            dispatch_semaphore_signal(started);
            assert(dispatch_semaphore_wait(proceed, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)) == 0);
        }];
        assert(dispatch_semaphore_wait(started, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)) == 0);
        dispatch_semaphore_t posted = dispatch_semaphore_create(0);
        @autoreleasepool {
            QueueCapture *capture = [[QueueCapture alloc] init];
            id token = [center addObserverForName:@"queued" object:nil queue:queue usingBlock:^(NSNotification *note) { [capture touch]; }];
            [capture release];
            dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
                @autoreleasepool { [center postNotificationName:@"queued" object:nil]; }
                dispatch_semaphore_signal(posted);
            });
            unsigned attempts = 0;
            while (queue.operationCount < 2 && attempts++ < 2000) {
                [NSThread sleepForTimeInterval:0.001];
            }
            assert(queue.operationCount >= 2);
            [center removeObserver:token];
            printf("QUEUED beforeContinue delivered=%u destroyed=%u\n", atomic_load(&delivered), atomic_load(&destroyed));
            dispatch_semaphore_signal(proceed);
            assert(dispatch_semaphore_wait(posted, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)) == 0);
            [queue waitUntilAllOperationsAreFinished];
        }
        printf("QUEUED afterOperations delivered=%u destroyed=%u\n", atomic_load(&delivered), atomic_load(&destroyed));
#ifdef POMLET_DARLING
        assert(atomic_load(&delivered) == 1);
#else
        assert(atomic_load(&delivered) == 0);
        assert(atomic_load(&destroyed) == 1);
#endif
        dispatch_release(posted);
        dispatch_release(started);dispatch_release(proceed);
        [queue release];[center release];
    }
    return 0;
}
