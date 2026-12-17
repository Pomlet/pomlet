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

#import <Intents/INIntentResponse.h>

static NSString *const INIntentResponseUserActivityKey = @"userActivity";

@implementation INIntentResponse

+ (BOOL)supportsSecureCoding
{
	return YES;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
	self = [super init];
	if (self)
		_userActivity = [[coder decodeObjectOfClass:[NSUserActivity class] forKey:INIntentResponseUserActivityKey] retain];
	return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
	if ([_userActivity conformsToProtocol:@protocol(NSCoding)])
		[coder encodeObject:_userActivity forKey:INIntentResponseUserActivityKey];
}

- (id)copyWithZone:(NSZone *)zone
{
	INIntentResponse *copy = [[[self class] allocWithZone:zone] init];
	copy.userActivity = _userActivity;
	return copy;
}

- (void)dealloc
{
	[_userActivity release];
	[super dealloc];
}

@end
