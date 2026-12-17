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

#import <Foundation/Foundation.h>
#import <Intents/INFocusStatus.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, INFocusStatusAuthorizationStatus) {
	INFocusStatusAuthorizationStatusNotDetermined = 0,
	INFocusStatusAuthorizationStatusRestricted,
	INFocusStatusAuthorizationStatusDenied,
	INFocusStatusAuthorizationStatusAuthorized,
};

API_AVAILABLE(macos(12.0))
@interface INFocusStatusCenter : NSObject

@property (class, readonly, strong, NS_NONATOMIC_IOSONLY) INFocusStatusCenter *defaultCenter;

@property (readonly, strong, NS_NONATOMIC_IOSONLY) INFocusStatus *focusStatus;

@property (readonly, NS_NONATOMIC_IOSONLY) INFocusStatusAuthorizationStatus authorizationStatus;

- (void)requestAuthorizationWithCompletionHandler:(nullable void (^)(INFocusStatusAuthorizationStatus status))completionHandler;

@end

NS_ASSUME_NONNULL_END
