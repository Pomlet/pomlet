/*
 This file is part of Darling.

 Copyright (C) 2026 Darling Developers

 Darling is free software: you can redistribute it and/or modify
 it under the terms of the GNU General Public License as published by
 the Free Software Foundation, either version 3 of the License, or
 (at your option) any later version.

 Darling is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU General Public License for more details.

 You should have received a copy of the GNU General Public License
 along with Darling.  If not, see <http://www.gnu.org/licenses/>.
*/

#import <Intents/INFocusStatusCenter.h>
#import <dispatch/dispatch.h>
#import <stdatomic.h>

// The host has no Focus modes and no permission prompt, so a request is granted and an authorized app reads that no
// Focus is active. The grant lasts for the process.
static _Atomic INFocusStatusAuthorizationStatus authorizationStatus = INFocusStatusAuthorizationStatusNotDetermined;

@implementation INFocusStatusCenter

+ (INFocusStatusCenter *)defaultCenter
{
	static INFocusStatusCenter *center;
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		center = [[INFocusStatusCenter alloc] init];
	});
	return center;
}

- (INFocusStatusAuthorizationStatus)authorizationStatus
{
	return atomic_load(&authorizationStatus);
}

- (INFocusStatus *)focusStatus
{
	NSNumber *isFocused = self.authorizationStatus == INFocusStatusAuthorizationStatusAuthorized ? @NO : nil;
	return [[[INFocusStatus alloc] initWithIsFocused:isFocused] autorelease];
}

- (void)requestAuthorizationWithCompletionHandler:(void (^)(INFocusStatusAuthorizationStatus))completionHandler
{
	atomic_store(&authorizationStatus, INFocusStatusAuthorizationStatusAuthorized);
	if (!completionHandler)
		return;

	void (^handler)(INFocusStatusAuthorizationStatus) = [completionHandler copy];
	dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
		handler(INFocusStatusAuthorizationStatusAuthorized);
		[handler release];
	});
}

@end
