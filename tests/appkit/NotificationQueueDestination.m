#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#include <stdio.h>

@interface DeliveryProbe : NSObject {
    unsigned _deliveries;
}
@property(readonly) unsigned deliveries;
- (void)receive:(NSNotification *)notification;
@end

@implementation DeliveryProbe
@synthesize deliveries = _deliveries;
- (void)receive:(NSNotification *)notification
{
    ++_deliveries;
}
@end

static void keepAlive(void *unused) {}

static BOOL check(NSNotificationQueue *queue, DeliveryProbe *destination,
                  DeliveryProbe *other, NSPostingStyle style)
{
    unsigned expected = destination.deliveries + 1;
    unsigned otherBefore = other.deliveries;
    [queue enqueueNotification:[NSNotification notificationWithName:@"PomletQueueDestination" object:nil]
                 postingStyle:style coalesceMask:NSNotificationNoCoalescing forModes:nil];
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:0.2];
    while (destination.deliveries < expected && [deadline timeIntervalSinceNow] > 0)
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.01, false);
    BOOL valid = destination.deliveries == expected && other.deliveries == otherBefore;
    printf("NOTIFICATION DESTINATION style=%lu delivered=%u leaked=%u pass=%d\n",
           (unsigned long)style, destination.deliveries - (expected - 1),
           other.deliveries - otherBefore, valid);
    return valid;
}

int main(void)
{
    setbuf(stdout, NULL);
    @autoreleasepool {
        NSNotificationCenter *privateCenter = [[NSNotificationCenter alloc] init];
        NSNotificationCenter *defaultCenter = [NSNotificationCenter defaultCenter];
        DeliveryProbe *privateProbe = [[DeliveryProbe alloc] init];
        DeliveryProbe *defaultProbe = [[DeliveryProbe alloc] init];
        [privateCenter addObserver:privateProbe selector:@selector(receive:)
                            name:@"PomletQueueDestination" object:nil];
        [defaultCenter addObserver:defaultProbe selector:@selector(receive:)
                            name:@"PomletQueueDestination" object:nil];
        NSNotificationQueue *queue = [[NSNotificationQueue alloc] initWithNotificationCenter:privateCenter];
        CFRunLoopSourceContext context = { .perform = keepAlive };
        CFRunLoopSourceRef source = CFRunLoopSourceCreate(NULL, 0, &context);
        CFRunLoopAddSource(CFRunLoopGetCurrent(), source, kCFRunLoopDefaultMode);

        BOOL valid = YES;
        for (unsigned style = NSPostWhenIdle; style <= NSPostNow; ++style)
            valid = check(queue, privateProbe, defaultProbe, style) && valid;
        for (unsigned style = NSPostWhenIdle; style <= NSPostNow; ++style)
            valid = check([NSNotificationQueue defaultQueue], defaultProbe, privateProbe, style) && valid;

        CFRunLoopSourceInvalidate(source);
        CFRelease(source);
        [queue release];
        [privateCenter removeObserver:privateProbe];
        [defaultCenter removeObserver:defaultProbe];
        [privateProbe release];
        [defaultProbe release];
        [privateCenter release];
        return valid ? 0 : 1;
    }
}
