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

#import <CoreSpotlight/CSSearchableItemAttributeSet.h>
#import "CSItemIdentifiers.h"

// A value container: Darling has no Spotlight index to hand the attributes to.
@implementation CSSearchableItemAttributeSet

@synthesize contentType = _contentType;
@synthesize identifier = _identifier;
@synthesize title = _title;
@synthesize displayName = _displayName;
@synthesize path = _path;
@synthesize contentURL = _contentURL;
@synthesize thumbnailURL = _thumbnailURL;
@synthesize thumbnailData = _thumbnailData;
@synthesize contentDescription = _contentDescription;
@synthesize keywords = _keywords;
@synthesize creator = _creator;
@synthesize fileSize = _fileSize;
@synthesize contentCreationDate = _contentCreationDate;
@synthesize contentModificationDate = _contentModificationDate;
@synthesize _itemUniqueIdentifier = _uniqueIdentifier;
@synthesize _itemDomainIdentifier = _domainIdentifier;
@synthesize _itemIsUpdate = _isUpdate;

- (instancetype)initWithItemContentType:(NSString *)itemContentType
{
    if ((self = [super init])) {
        // QUIRK: macOS retains, rather than copies, the type passed here; the setter copies. Black-box
        // observation on macOS 26. Test: tests/src/corespotlight_items.m
        _contentType = [itemContentType retain];
    }
    return self;
}

- (instancetype)initWithContentType:(UTType *)contentType
{
    return [self initWithItemContentType:[contentType identifier]];
}

- (id)copyWithZone:(NSZone *)zone
{
    // The copy shares the stored values; later setters on either object are independent.
    CSSearchableItemAttributeSet *copy = [[[self class] allocWithZone:zone] init];
    copy->_contentType = [_contentType retain];
    copy->_identifier = [_identifier retain];
    copy->_title = [_title retain];
    copy->_displayName = [_displayName retain];
    copy->_path = [_path retain];
    copy->_contentURL = [_contentURL retain];
    copy->_thumbnailURL = [_thumbnailURL retain];
    copy->_thumbnailData = [_thumbnailData retain];
    copy->_contentDescription = [_contentDescription retain];
    copy->_keywords = [_keywords retain];
    copy->_creator = [_creator retain];
    copy->_fileSize = [_fileSize retain];
    copy->_contentCreationDate = [_contentCreationDate retain];
    copy->_contentModificationDate = [_contentModificationDate retain];
    copy->_uniqueIdentifier = [_uniqueIdentifier retain];
    copy->_domainIdentifier = [_domainIdentifier retain];
    copy->_isUpdate = _isUpdate;
    return copy;
}

- (void)dealloc
{
    [_contentType release];
    [_identifier release];
    [_title release];
    [_displayName release];
    [_path release];
    [_contentURL release];
    [_thumbnailURL release];
    [_thumbnailData release];
    [_contentDescription release];
    [_keywords release];
    [_creator release];
    [_fileSize release];
    [_contentCreationDate release];
    [_contentModificationDate release];
    [_uniqueIdentifier release];
    [_domainIdentifier release];
    [super dealloc];
}

@end
