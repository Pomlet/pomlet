#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#include <stdio.h>

static NSString *const alternateMode = @"PomletNotificationMode";

@interface ModeProbe : NSObject {
    unsigned _defaultDeliveries;
    unsigned _alternateDeliveries;
    NSMutableArray *_order;
}
@property(readonly) unsigned defaultDeliveries;
@property(readonly) unsigned alternateDeliveries;
@property(readonly) NSArray *order;
- (void)receive:(NSNotification *)notification;
@end

@implementation ModeProbe
@synthesize defaultDeliveries = _defaultDeliveries, alternateDeliveries = _alternateDeliveries;
- (NSArray *)order { return _order; }
- (void)dealloc
{
    [_order release];
    [super dealloc];
}
- (void)receive:(NSNotification *)notification
{
    if (notification.object) {
        if (!_order)
            _order = [[NSMutableArray alloc] init];
        [_order addObject:notification.object];
    }
    if ([notification.name isEqualToString:@"PomletNotificationDefault"])
        ++_defaultDeliveries;
    else
        ++_alternateDeliveries;
}
@end

static void keepAlive(void *unused) {}

static BOOL check(NSPostingStyle style)
{
    NSNotificationCenter *center = [[NSNotificationCenter alloc] init];
    NSNotificationQueue *queue = [[NSNotificationQueue alloc] initWithNotificationCenter:center];
    ModeProbe *probe = [[ModeProbe alloc] init];
    [center addObserver:probe selector:@selector(receive:) name:nil object:nil];
    [queue enqueueNotification:[NSNotification notificationWithName:@"PomletNotificationDefault" object:nil]
                 postingStyle:style coalesceMask:NSNotificationNoCoalescing forModes:@[NSDefaultRunLoopMode]];
    [queue enqueueNotification:[NSNotification notificationWithName:@"PomletNotificationAlternate" object:nil]
                 postingStyle:style coalesceMask:NSNotificationNoCoalescing forModes:@[alternateMode]];

    CFRunLoopRunInMode((CFStringRef)alternateMode, 0.02, false);
    BOOL isolated = probe.defaultDeliveries == 0 && probe.alternateDeliveries == 1;
    CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.02, false);
    BOOL complete = probe.defaultDeliveries == 1 && probe.alternateDeliveries == 1;
    printf("NOTIFICATION MODES style=%lu isolated=%d complete=%d\n",
           (unsigned long)style, isolated, complete);
    NSNotification *reused = [NSNotification notificationWithName:@"PomletNotificationAlternate" object:nil];
    [queue enqueueNotification:reused postingStyle:style
                 coalesceMask:NSNotificationNoCoalescing forModes:@[NSDefaultRunLoopMode]];
    [queue dequeueNotificationsMatching:reused coalesceMask:NSNotificationCoalescingOnName];
    [queue enqueueNotification:reused postingStyle:style
                 coalesceMask:NSNotificationNoCoalescing forModes:@[alternateMode]];
    unsigned before = probe.alternateDeliveries;
    CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.02, false);
    BOOL cancelled = probe.alternateDeliveries == before;
    CFRunLoopRunInMode((CFStringRef)alternateMode, 0.02, false);
    cancelled = cancelled && probe.alternateDeliveries == before + 1;
    printf("NOTIFICATION REUSED OBJECT style=%lu isolated=%d\n", (unsigned long)style, cancelled);

    before = probe.alternateDeliveries;
    [queue enqueueNotification:reused postingStyle:style
                 coalesceMask:NSNotificationNoCoalescing forModes:@[NSRunLoopCommonModes]];
    CFRunLoopRunInMode((CFStringRef)alternateMode, 0.02, false);
    BOOL common = probe.alternateDeliveries == before + 1;
    CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.02, false);
    common = common && probe.alternateDeliveries == before + 1;
    printf("NOTIFICATION COMMON MODE style=%lu once=%d\n", (unsigned long)style, common);

    before = probe.alternateDeliveries;
    for (unsigned i = 0; i < 3; ++i)
        [queue enqueueNotification:reused postingStyle:style
                     coalesceMask:NSNotificationNoCoalescing forModes:@[alternateMode]];
    [queue dequeueNotificationsMatching:reused coalesceMask:NSNotificationCoalescingOnName];
    CFRunLoopRunInMode((CFStringRef)alternateMode, 0.02, false);
    BOOL cancelledAll = probe.alternateDeliveries == before;
    printf("NOTIFICATION CANCEL ALL style=%lu removedAll=%d\n", (unsigned long)style, cancelledAll);

    NSString *lateMode = [NSString stringWithFormat:@"PomletLateCommonMode%lu", (unsigned long)style];
    CFRunLoopSourceContext lateContext = { .perform = keepAlive };
    CFRunLoopSourceRef lateSource = CFRunLoopSourceCreate(NULL, 0, &lateContext);
    CFRunLoopAddSource(CFRunLoopGetCurrent(), lateSource, (CFStringRef)lateMode);
    for (unsigned i = 0; i < 5; ++i)
        [queue enqueueNotification:[NSNotification notificationWithName:@"PomletNotificationAlternate" object:@(i)]
                     postingStyle:style coalesceMask:NSNotificationNoCoalescing forModes:@[NSRunLoopCommonModes]];
    CFRunLoopAddCommonMode(CFRunLoopGetCurrent(), (CFStringRef)lateMode);
    CFRunLoopRunInMode((CFStringRef)lateMode, 0.02, false);
    BOOL fifo = [probe.order isEqualToArray:@[@0, @1, @2, @3, @4]];
    printf("NOTIFICATION LATE COMMON MODE style=%lu fifo=%d\n", (unsigned long)style, fifo);
    CFRunLoopSourceInvalidate(lateSource);
    CFRelease(lateSource);

    [center removeObserver:probe];
    [probe release];
    [queue release];
    [center release];
    return isolated && complete && cancelled && common && cancelledAll && fifo;
}

int main(void)
{
    setbuf(stdout, NULL);
    @autoreleasepool {
        CFRunLoopSourceContext context = { .perform = keepAlive };
        CFRunLoopSourceRef source = CFRunLoopSourceCreate(NULL, 0, &context);
        CFRunLoopAddSource(CFRunLoopGetCurrent(), source, kCFRunLoopDefaultMode);
        CFRunLoopAddSource(CFRunLoopGetCurrent(), source, (CFStringRef)alternateMode);
        CFRunLoopAddCommonMode(CFRunLoopGetCurrent(), (CFStringRef)alternateMode);
        BOOL valid = check(NSPostASAP);
        valid = check(NSPostWhenIdle) && valid;
        CFRunLoopSourceInvalidate(source);
        CFRelease(source);
        return valid ? 0 : 1;
    }
}
