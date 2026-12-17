// CFLAGS: -framework Foundation -framework AdSupport
// Copyright (C) 2026 Darling Developers
//
// Without tracking authorization, ASIdentifierManager reports tracking disabled and the all-zero advertising identifier.
#import <Foundation/Foundation.h>
#import <AdSupport/AdSupport.h>
#include <stdio.h>

int main(void)
{
	int failures = 0;
	@autoreleasepool {
		ASIdentifierManager *manager = [ASIdentifierManager sharedManager];
		if (manager != [ASIdentifierManager sharedManager]) {
			printf("FAIL: sharedManager is not shared\n");
			failures++;
		}
		NSString *identifier = manager.advertisingIdentifier.UUIDString;
		if (![identifier isEqualToString:@"00000000-0000-0000-0000-000000000000"]) {
			printf("FAIL: advertisingIdentifier is %s\n", identifier.UTF8String);
			failures++;
		}
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
		if (manager.isAdvertisingTrackingEnabled) {
#pragma clang diagnostic pop
			printf("FAIL: tracking is enabled\n");
			failures++;
		}
	}
	if (failures == 0)
		printf("OK\n");
	return failures != 0;
}
