/*
 This file is part of Darling.

 Copyright (C) 2026 Darling developers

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

#import <CoreSpotlight/CSSearchableItem.h>
#import <CoreSpotlight/CSSearchableItemAttributeSet.h>
#import "CSItemIdentifiers.h"

// Darling never delivers Spotlight activities, and the documentation gives no string values, so
// these only have to be stable, distinct strings.
NSString * const CSSearchableItemActionType = @"CSSearchableItemActionType";
NSString * const CSSearchableItemActivityIdentifier = @"CSSearchableItemActivityIdentifier";

@implementation CSSearchableItem

@synthesize attributeSet = _attributeSet;

- (instancetype)initWithUniqueIdentifier:(NSString *)uniqueIdentifier
                        domainIdentifier:(NSString *)domainIdentifier
                            attributeSet:(CSSearchableItemAttributeSet *)attributeSet
{
    if ((self = [super init])) {
        _attributeSet = [attributeSet retain];

        // QUIRK: on macOS the identifiers are stored in the attribute set, so items sharing one share their
        // identifiers, and a nil domain leaves the set's domain unchanged. A nil unique identifier is replaced
        // with a UUID, as documented. Black-box observation on macOS 26. Test: tests/src/corespotlight_items.m
        attributeSet._itemUniqueIdentifier = uniqueIdentifier ?: [[NSUUID UUID] UUIDString];
        if (domainIdentifier != nil) {
            attributeSet._itemDomainIdentifier = domainIdentifier;
        }
    }
    return self;
}

- (void)dealloc
{
    [_attributeSet release];
    [_expirationDate release];
    [super dealloc];
}

- (NSString *)uniqueIdentifier { return _attributeSet._itemUniqueIdentifier; }
- (void)setUniqueIdentifier:(NSString *)value { _attributeSet._itemUniqueIdentifier = value; }

- (NSString *)domainIdentifier { return _attributeSet._itemDomainIdentifier; }
- (void)setDomainIdentifier:(NSString *)value { _attributeSet._itemDomainIdentifier = value; }

- (BOOL)isUpdate { return _attributeSet._itemIsUpdate; }
- (void)setIsUpdate:(BOOL)value { _attributeSet._itemIsUpdate = value; }

- (NSDate *)expirationDate
{
    // GUESS: the documentation does not give the default. Darling keeps no index, so nothing expires.
    return _expirationDate ?: [NSDate distantFuture];
}

- (void)setExpirationDate:(NSDate *)value
{
    NSDate *copy = [value copy];
    [_expirationDate release];
    _expirationDate = copy;
}

- (void)setAttributeSet:(CSSearchableItemAttributeSet *)attributeSet
{
    // The item keeps its identifiers when its attributes are replaced.
    if (attributeSet != _attributeSet) {
        attributeSet._itemUniqueIdentifier = _attributeSet._itemUniqueIdentifier;
        attributeSet._itemDomainIdentifier = _attributeSet._itemDomainIdentifier;
        attributeSet._itemIsUpdate = _attributeSet._itemIsUpdate;
        [_attributeSet release];
        _attributeSet = [attributeSet retain];
    }
}

- (id)copyWithZone:(NSZone *)zone
{
    // The copy gets its own attribute set, so later identifier changes are independent.
    CSSearchableItemAttributeSet *attributes = [_attributeSet copyWithZone:zone];
    CSSearchableItem *copy = [[[self class] allocWithZone:zone] initWithUniqueIdentifier:self.uniqueIdentifier
                                                                    domainIdentifier:self.domainIdentifier
                                                                        attributeSet:attributes];
    [attributes release];
    copy->_expirationDate = [_expirationDate copy];
    return copy;
}

@end
