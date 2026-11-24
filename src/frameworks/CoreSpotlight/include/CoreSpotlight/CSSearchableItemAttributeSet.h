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

#ifndef _CSSEARCHABLEITEMATTRIBUTESET_H_
#define _CSSEARCHABLEITEMATTRIBUTESET_H_

#import <Foundation/Foundation.h>
#import <UniformTypeIdentifiers/UTType.h>

NS_ASSUME_NONNULL_BEGIN

// The SDK splits the attributes into categories (General, Documents, Media, ...). Only those Darling
// stores are declared, in one interface.
API_AVAILABLE(macos(10.13))
@interface CSSearchableItemAttributeSet : NSObject <NSCopying> {
@private
    NSString *_contentType;
    NSString *_identifier;
    NSString *_title;
    NSString *_displayName;
    NSString *_path;
    NSURL *_contentURL;
    NSURL *_thumbnailURL;
    NSData *_thumbnailData;
    NSString *_contentDescription;
    NSArray<NSString *> *_keywords;
    NSString *_creator;
    NSNumber *_fileSize;
    NSDate *_contentCreationDate;
    NSDate *_contentModificationDate;
    // The item identifiers live here: items sharing an attribute set share them.
    NSString *_uniqueIdentifier;
    NSString *_domainIdentifier;
    BOOL _isUpdate;
}

- (instancetype)initWithItemContentType:(NSString *)itemContentType;
- (instancetype)initWithContentType:(UTType *)contentType API_AVAILABLE(macos(11.0));

@property (nullable, copy) NSString *contentType;
@property (nullable, copy) NSString *identifier;
@property (nullable, copy) NSString *title;
@property (nullable, copy) NSString *displayName;
@property (nullable, copy) NSString *path;
@property (nullable, strong) NSURL *contentURL;
@property (nullable, strong) NSURL *thumbnailURL;
@property (nullable, copy) NSData *thumbnailData;
@property (nullable, copy) NSString *contentDescription;
@property (nullable, copy) NSArray<NSString *> *keywords;
@property (nullable, copy) NSString *creator;
@property (nullable, strong) NSNumber *fileSize;
@property (nullable, strong) NSDate *contentCreationDate;
@property (nullable, strong) NSDate *contentModificationDate;

@end

NS_ASSUME_NONNULL_END

#endif
