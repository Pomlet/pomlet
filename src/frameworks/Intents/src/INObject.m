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

#import <Intents/INObject.h>

static NSString *const INObjectIdentifierKey = @"identifier";
static NSString *const INObjectDisplayStringKey = @"displayString";
static NSString *const INObjectPronunciationHintKey = @"pronunciationHint";
static NSString *const INObjectSubtitleStringKey = @"subtitleString";

@implementation INObject

+ (BOOL)supportsSecureCoding
{
	return YES;
}

- (instancetype)init
{
	return [self initWithIdentifier:nil displayString:@"" pronunciationHint:nil];
}

- (instancetype)initWithIdentifier:(NSString *)identifier displayString:(NSString *)displayString
{
	return [self initWithIdentifier:identifier displayString:displayString pronunciationHint:nil];
}

- (instancetype)initWithIdentifier:(NSString *)identifier displayString:(NSString *)displayString pronunciationHint:(NSString *)pronunciationHint
{
	self = [super init];
	if (self) {
		_identifier = [identifier copy];
		_displayString = [(displayString ?: @"") copy];
		_pronunciationHint = [pronunciationHint copy];
	}
	return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
	self = [self initWithIdentifier:[coder decodeObjectOfClass:[NSString class] forKey:INObjectIdentifierKey]
		displayString:[coder decodeObjectOfClass:[NSString class] forKey:INObjectDisplayStringKey]
		pronunciationHint:[coder decodeObjectOfClass:[NSString class] forKey:INObjectPronunciationHintKey]];
	if (self)
		_subtitleString = [[coder decodeObjectOfClass:[NSString class] forKey:INObjectSubtitleStringKey] copy];
	return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
	[coder encodeObject:_identifier forKey:INObjectIdentifierKey];
	[coder encodeObject:_displayString forKey:INObjectDisplayStringKey];
	[coder encodeObject:_pronunciationHint forKey:INObjectPronunciationHintKey];
	[coder encodeObject:_subtitleString forKey:INObjectSubtitleStringKey];
}

- (id)copyWithZone:(NSZone *)zone
{
	INObject *copy = [[[self class] allocWithZone:zone] initWithIdentifier:_identifier displayString:_displayString pronunciationHint:_pronunciationHint];
	copy.subtitleString = _subtitleString;
	return copy;
}

- (void)dealloc
{
	[_identifier release];
	[_displayString release];
	[_pronunciationHint release];
	[_subtitleString release];
	[super dealloc];
}

- (NSString *)spokenPhrase
{
	return _displayString;
}

- (NSString *)vocabularyIdentifier
{
	return _identifier;
}

- (BOOL)isEqual:(id)other
{
	if (![other isKindOfClass:[INObject class]])
		return NO;

	INObject *object = other;
	return (_identifier == object.identifier || [_identifier isEqual:object.identifier])
		&& [_displayString isEqual:object.displayString]
		&& (_pronunciationHint == object.pronunciationHint || [_pronunciationHint isEqual:object.pronunciationHint]);
}

- (NSUInteger)hash
{
	return [_identifier hash] ^ [_displayString hash];
}

- (NSString *)description
{
	return [NSString stringWithFormat:@"<%@: %p> identifier: %@, displayString: %@", [self class], self, _identifier, _displayString];
}

@end
