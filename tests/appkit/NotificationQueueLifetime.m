#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#include <stdio.h>

static unsigned releasedSenders;
@interface QueuedSender : NSObject
@end
@implementation QueuedSender
- (void)dealloc
{
    ++releasedSenders;
    [super dealloc];
}
@end

static BOOL check(unsigned scenario, NSPostingStyle style)
{
    unsigned before = releasedSenders;
    NSNotificationQueue *queue = [[NSNotificationQueue alloc] init];
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    QueuedSender *sender = [[QueuedSender alloc] init];
    NSNotification *notification = [[NSNotification alloc] initWithName:@"PomletQueueLifetime"
                                                               object:sender userInfo:nil];
    [sender release];
    NSArray *modes = scenario == 1 ? @[] : @[@"PomletNeverEnteredNotificationMode"];
    [queue enqueueNotification:notification postingStyle:style
                 coalesceMask:NSNotificationNoCoalescing forModes:modes];
    [notification release];
    if (scenario == 2) {
        [queue release];
        queue = nil;
    } else {
        [queue dequeueNotificationsMatching:[NSNotification notificationWithName:@"PomletQueueLifetime" object:nil]
                               coalesceMask:NSNotificationCoalescingOnName];
    }
    [pool drain];
    BOOL valid = releasedSenders == before + 1;
    printf("NOTIFICATION LIFETIME scenario=%u style=%lu released=%d\n", scenario, (unsigned long)style, valid);
    [queue release];
    return valid;
}

int main(void)
{
    setbuf(stdout, NULL);
    @autoreleasepool {
        BOOL valid = YES;
        for (unsigned scenario = 0; scenario < 3; ++scenario) {
            valid = check(scenario, NSPostASAP) && valid;
            valid = check(scenario, NSPostWhenIdle) && valid;
        }
        return valid ? 0 : 1;
    }
}
