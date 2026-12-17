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

#import <Intents/INFocusStatus.h>

static NSString *const INFocusStatusIsFocusedKey = @"isFocused";

@implementation INFocusStatus

+ (BOOL)supportsSecureCoding
{
	return YES;
}

- (instancetype)init
{
	return [self initWithIsFocused:nil];
}

- (instancetype)initWithIsFocused:(NSNumber *)isFocused
{
	self = [super init];
	if (self)
		_isFocused = [isFocused copy];
	return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
	return [self initWithIsFocused:[coder decodeObjectOfClass:[NSNumber class] forKey:INFocusStatusIsFocusedKey]];
}

- (void)encodeWithCoder:(NSCoder *)coder
{
	[coder encodeObject:_isFocused forKey:INFocusStatusIsFocusedKey];
}

- (id)copyWithZone:(NSZone *)zone
{
	return [self retain];
}

- (void)dealloc
{
	[_isFocused release];
	[super dealloc];
}

- (BOOL)isEqual:(id)other
{
	if (![other isKindOfClass:[INFocusStatus class]])
		return NO;

	NSNumber *otherFocused = ((INFocusStatus *)other).isFocused;
	return _isFocused == otherFocused || [_isFocused isEqual:otherFocused];
}

- (NSUInteger)hash
{
	return [_isFocused hash];
}

@end
