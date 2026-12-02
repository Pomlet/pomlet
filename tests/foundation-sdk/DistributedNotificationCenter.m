#import <Foundation/Foundation.h>
#include <stdio.h>
#include <stdlib.h>

static void check(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "DISTRIBUTED CENTER FAIL %s\n", message);
        exit(21);
    }
}

int main(void) {
    @autoreleasepool {
        NSDistributedNotificationCenter *center = [NSDistributedNotificationCenter defaultCenter];
        check(center != nil, "default center exists");
        check([center isKindOfClass:[NSDistributedNotificationCenter class]], "center class");
        check(center != (id)[NSNotificationCenter defaultCenter], "separate from local center");
        check(center == [NSDistributedNotificationCenter defaultCenter], "stable identity");
        check(center == [NSDistributedNotificationCenter
                notificationCenterForType:@"_NSLocalNotificationCenter"], "local distributed type");

        check(!center.suspended, "not suspended initially");
        center.suspended = YES;
        check(center.suspended, "suspension state retained");
        center.suspended = NO;

        __block NSUInteger calls = 0;
        id first = [center addObserverForName:@"org.pomlet.tests.DistributedCenterIdentity"
                object:nil queue:nil usingBlock:^(NSNotification *notification) { ++calls; }];
        id second = [center addObserverForName:@"org.pomlet.tests.DistributedCenterIdentity"
                object:nil queue:nil usingBlock:^(NSNotification *notification) { ++calls; }];
        check(first != nil && second != nil, "observer tokens exist");
        check(first != second, "registrations have distinct tokens");
        check(calls == 0, "registration does not deliver a notification");
        [center removeObserver:first];
        [center removeObserver:second];

        puts("DISTRIBUTED CENTER PASS identity, type, suspension, block registration");
    }
    return 0;
}
