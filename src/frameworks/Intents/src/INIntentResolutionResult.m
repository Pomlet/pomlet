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

#import <Intents/INObjectResolutionResult.h>

typedef NS_ENUM(NSInteger, INResolutionKind) {
	INResolutionKindNeedsValue,
	INResolutionKindNotRequired,
	INResolutionKindUnsupported,
	INResolutionKindSuccess,
	INResolutionKindDisambiguation,
	INResolutionKindConfirmationRequired,
};

@interface INIntentResolutionResult () {
@package
	INResolutionKind _kind;
	id _items;
}
@end

@implementation INIntentResolutionResult

+ (instancetype)_resultWithKind:(INResolutionKind)kind items:(id)items
{
	INIntentResolutionResult *result = [[[self alloc] _init] autorelease];
	result->_kind = kind;
	result->_items = [items copy];
	return result;
}

- (instancetype)_init
{
	return [super init];
}

+ (instancetype)needsValue
{
	return [self _resultWithKind:INResolutionKindNeedsValue items:nil];
}

+ (instancetype)notRequired
{
	return [self _resultWithKind:INResolutionKindNotRequired items:nil];
}

+ (instancetype)unsupported
{
	return [self _resultWithKind:INResolutionKindUnsupported items:nil];
}

- (void)dealloc
{
	[_items release];
	[super dealloc];
}

@end

@implementation INObjectResolutionResult

+ (instancetype)successWithResolvedObject:(INObject *)resolvedObject
{
	return [self _resultWithKind:INResolutionKindSuccess items:resolvedObject];
}

+ (instancetype)disambiguationWithObjectsToDisambiguate:(NSArray<INObject *> *)objectsToDisambiguate
{
	return [self _resultWithKind:INResolutionKindDisambiguation items:objectsToDisambiguate];
}

+ (instancetype)confirmationRequiredWithObjectToConfirm:(INObject *)objectToConfirm
{
	return [self _resultWithKind:INResolutionKindConfirmationRequired items:objectToConfirm];
}

@end
