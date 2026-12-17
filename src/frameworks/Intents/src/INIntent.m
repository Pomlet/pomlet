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

#import <Intents/INIntent.h>

static NSString *const INIntentIdentifierKey = @"identifier";
static NSString *const INIntentSuggestedInvocationPhraseKey = @"suggestedInvocationPhrase";

@implementation INIntent

+ (BOOL)supportsSecureCoding
{
	return YES;
}

- (instancetype)init
{
	self = [super init];
	if (self)
		_identifier = [[[NSUUID UUID] UUIDString] copy];
	return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
	self = [super init];
	if (self) {
		_identifier = [[coder decodeObjectOfClass:[NSString class] forKey:INIntentIdentifierKey] copy];
		_suggestedInvocationPhrase = [[coder decodeObjectOfClass:[NSString class] forKey:INIntentSuggestedInvocationPhraseKey] copy];
	}
	return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
	[coder encodeObject:_identifier forKey:INIntentIdentifierKey];
	[coder encodeObject:_suggestedInvocationPhrase forKey:INIntentSuggestedInvocationPhraseKey];
}

// A copy is the same intent, so it keeps the identifier.
- (id)copyWithZone:(NSZone *)zone
{
	INIntent *copy = [[[self class] allocWithZone:zone] init];
	if (copy) {
		[copy->_identifier release];
		copy->_identifier = [_identifier copy];
		copy->_suggestedInvocationPhrase = [_suggestedInvocationPhrase copy];
	}
	return copy;
}

- (void)dealloc
{
	[_identifier release];
	[_suggestedInvocationPhrase release];
	[super dealloc];
}

// Darling has no Siri, so intents have no spoken description.
- (NSString *)intentDescription
{
	return nil;
}

@end
