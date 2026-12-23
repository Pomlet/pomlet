#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

@interface PresenterDocument : NSDocument
@end

@implementation PresenterDocument
- (NSData *)dataOfType:(NSString *)typeName error:(NSError **)outError {
    return [NSData data];
}
@end

static void spinUntil(BOOL (^done)(void)) {
    NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:5];
    while (!done() && [limit timeIntervalSinceNow] > 0)
        [[NSRunLoop mainRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    assert(done());
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        assert([NSDocument conformsToProtocol:@protocol(NSFilePresenter)]);

        PresenterDocument *document = [[PresenterDocument alloc] init];
        PresenterDocument *other = [[PresenterDocument alloc] init];
        assert(document.presentedItemURL == nil);

        NSURL *url = [NSURL fileURLWithPath:@"/tmp/presenter-document.txt"];
        document.fileURL = url;
        assert([document.presentedItemURL isEqual:url]);

        NSOperationQueue *queue = document.presentedItemOperationQueue;
        assert(queue != nil && queue == document.presentedItemOperationQueue);
        assert(queue.maxConcurrentOperationCount == 1);
        assert(other.presentedItemOperationQueue != queue);

        __block NSURL *seen = nil;
        [queue addOperationWithBlock:^{
            seen = [document.presentedItemURL retain];
        }];
        [queue waitUntilAllOperationsAreFinished];
        assert([seen isEqual:url]);
        [seen release];

        __block BOOL reacquired = NO;
        [document relinquishPresentedItemToReader:^(void (^reacquirer)(void)) {
            reacquirer();
            reacquired = YES;
        }];
        assert(reacquired);

        reacquired = NO;
        [document relinquishPresentedItemToWriter:^(void (^reacquirer)(void)) {
            reacquirer();
            reacquired = YES;
        }];
        assert(reacquired);

        __block BOOL saved = NO;
        [document savePresentedItemChangesWithCompletionHandler:^(NSError *error) {
            assert(error == nil);
            saved = YES;
        }];
        spinUntil(^{
            return saved;
        });

        NSURL *moved = [NSURL fileURLWithPath:@"/tmp/presenter-document-moved.txt"];
        [document presentedItemDidMoveToURL:moved];
        spinUntil(^{
            return [document.fileURL isEqual:moved];
        });
        assert([document.presentedItemURL isEqual:moved]);

        [other release];
        [document release];
    }
    puts("DOCUMENT FILE PRESENTER PASS URL, serial queue, relinquish, save and move");
}
