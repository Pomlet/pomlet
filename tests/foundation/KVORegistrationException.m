// An exception raised while registering or removing a KVO observer, and caught by the caller,
// leaves observer registration usable from other threads.
#import <Foundation/Foundation.h>
#include <stdio.h>

@interface Model : NSObject
@property NSInteger value;
@end

@implementation Model
@end

@interface Observer : NSObject
@end

@implementation Observer
- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
}
@end

static BOOL raises(void (^block)(void)) {
    @try {
        block();
    } @catch (NSException *exception) {
        return YES;
    }
    return NO;
}

int main(void) {
    @autoreleasepool {
        Model *model = [Model new];
        Observer *observer = [Observer new];
        [model addObserver:observer forKeyPath:@"value" options:0 context:NULL];

        if (!raises(^{ [model removeObserver:observer forKeyPath:@"value" context:(void *) 1]; })) {
            printf("KVO REGISTRATION EXCEPTION FAIL: removing an unregistered observer did not raise\n");
            return 1;
        }

        dispatch_semaphore_t done = dispatch_semaphore_create(0);
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{
            Model *other = [Model new];
            [other addObserver:observer forKeyPath:@"value" options:0 context:NULL];
            [other removeObserver:observer forKeyPath:@"value"];
            dispatch_semaphore_signal(done);
        });
        if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)) != 0) {
            printf("KVO REGISTRATION EXCEPTION FAIL: another thread blocked on observer registration\n");
            return 1;
        }

        [model removeObserver:observer forKeyPath:@"value"];
        printf("KVO REGISTRATION EXCEPTION PASS\n");
    }
    return 0;
}
