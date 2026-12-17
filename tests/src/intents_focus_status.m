// CFLAGS: -framework Foundation -framework Intents
// Copyright (C) 2026 Darling Developers
//
// INFocusStatusCenter reports no Focus status until the app requested authorization; the request completes on another
// thread with the granted status. INFocusStatus copies and archives its isFocused value.
#import <Foundation/Foundation.h>
#import <Intents/Intents.h>
#include <stdio.h>

static int failures;

static void expect(BOOL condition, const char *what)
{
	if (!condition) {
		printf("FAIL: %s\n", what);
		failures++;
	}
}

int main(void)
{
	@autoreleasepool {
		INFocusStatusCenter *center = INFocusStatusCenter.defaultCenter;
		expect(center == INFocusStatusCenter.defaultCenter, "defaultCenter is shared");
		expect(center.authorizationStatus == INFocusStatusAuthorizationStatusNotDetermined, "not determined before a request");
		expect(center.focusStatus != nil && center.focusStatus.isFocused == nil, "isFocused is nil before authorization");

		dispatch_semaphore_t done = dispatch_semaphore_create(0);
		__block INFocusStatusAuthorizationStatus granted = INFocusStatusAuthorizationStatusNotDetermined;
		[center requestAuthorizationWithCompletionHandler:^(INFocusStatusAuthorizationStatus status) {
			granted = status;
			dispatch_semaphore_signal(done);
		}];
		expect(dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)) == 0, "completion handler runs");
		expect(granted == INFocusStatusAuthorizationStatusAuthorized, "request is authorized");
		expect(center.authorizationStatus == INFocusStatusAuthorizationStatusAuthorized, "status is authorized after the request");
		expect([center.focusStatus.isFocused isEqual:@NO], "authorized app reads no active Focus");

		INFocusStatus *status = [[INFocusStatus alloc] initWithIsFocused:@YES];
		expect([[status copy] isEqual:status], "copy is equal");
		NSData *data = [NSKeyedArchiver archivedDataWithRootObject:status requiringSecureCoding:YES error:NULL];
		INFocusStatus *decoded = [NSKeyedUnarchiver unarchivedObjectOfClass:[INFocusStatus class] fromData:data error:NULL];
		expect([decoded.isFocused isEqual:@YES], "secure coding keeps isFocused");
		expect([[[INFocusStatus alloc] init] isFocused] == nil, "init leaves isFocused nil");
	}
	if (failures == 0)
		printf("OK\n");
	return failures != 0;
}
