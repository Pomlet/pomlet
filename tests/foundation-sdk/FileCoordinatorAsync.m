#import <Foundation/Foundation.h>
#include <dispatch/dispatch.h>
#include <pthread.h>
#include <assert.h>
#include <stdio.h>
#include <unistd.h>


static dispatch_semaphore_t tokenDestroyed;

@interface PomletCoordinationCapture : NSObject
@end

@implementation PomletCoordinationCapture
- (void)dealloc {
    dispatch_semaphore_signal(tokenDestroyed);
    [super dealloc];
}
@end

int main(void) {
    NSAutoreleasePool *outer = [NSAutoreleasePool new];
    NSString *name = [@"pomlet-owned-async-coordination-" stringByAppendingString:[[NSUUID UUID] UUIDString]];
    NSURL *url = [[NSURL fileURLWithPath:NSTemporaryDirectory()] URLByAppendingPathComponent:name];
    NSData *expected = [@"owned asynchronous coordination\n" dataUsingEncoding:NSUTF8StringEncoding];
    assert([expected writeToURL:url atomically:NO]);

    NSOperationQueue *queue = [NSOperationQueue new];
    queue.maxConcurrentOperationCount = 1;
    queue.suspended = YES;
    dispatch_semaphore_t completed = dispatch_semaphore_create(0);
    tokenDestroyed = dispatch_semaphore_create(0);
    pthread_t caller = pthread_self();
    __block NSUInteger calls = 0;

    NSAutoreleasePool *inner = [NSAutoreleasePool new];
    PomletCoordinationCapture *capture = [PomletCoordinationCapture new];
    NSFileCoordinator *coordinator = [[NSFileCoordinator alloc] initWithFilePresenter:nil];
    NSFileAccessIntent *intent = [NSFileAccessIntent readingIntentWithURL:url options:0];
    [coordinator coordinateAccessWithIntents:@[intent] queue:queue byAccessor:^(NSError *error) {
        assert(error == nil);
        assert([capture class] == [PomletCoordinationCapture class]);
        assert([NSOperationQueue currentQueue] == queue);
        assert(!pthread_equal(pthread_self(), caller));
        assert([[NSData dataWithContentsOfURL:intent.URL] isEqual:expected]);
        calls++;
        dispatch_semaphore_signal(completed);
    }];
    [capture release];
    [coordinator release];
    [inner drain];

    assert(dispatch_semaphore_wait(tokenDestroyed, DISPATCH_TIME_NOW) != 0);
    queue.suspended = NO;
    assert(dispatch_semaphore_wait(completed, dispatch_time(DISPATCH_TIME_NOW, 8 * NSEC_PER_SEC)) == 0);
    NSAutoreleasePool *waitingPool = [NSAutoreleasePool new];
    [queue waitUntilAllOperationsAreFinished];
    [waitingPool drain];
    assert(calls == 1);
    [queue release];
    assert(dispatch_semaphore_wait(tokenDestroyed, dispatch_time(DISPATCH_TIME_NOW, 8 * NSEC_PER_SEC)) == 0);

    assert(unlink([[url path] fileSystemRepresentation]) == 0);
    dispatch_release(tokenDestroyed);
    dispatch_release(completed);
    [outer drain];
    puts("ASYNC COORDINATION QUEUE CAPTURE LIFETIME PASS");

    return 0;
}
