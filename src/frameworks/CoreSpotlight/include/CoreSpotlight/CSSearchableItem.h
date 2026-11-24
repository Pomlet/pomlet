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

#ifndef _CSSEARCHABLEITEM_H_
#define _CSSEARCHABLEITEM_H_

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

extern NSString * const CSSearchableItemActionType API_AVAILABLE(macos(10.13));
extern NSString * const CSSearchableItemActivityIdentifier API_AVAILABLE(macos(10.13));

@class CSSearchableItemAttributeSet;

API_AVAILABLE(macos(10.13))
@interface CSSearchableItem : NSObject <NSCopying> {
@private
    CSSearchableItemAttributeSet *_attributeSet;
    NSDate *_expirationDate;
}

- (instancetype)initWithUniqueIdentifier:(nullable NSString *)uniqueIdentifier
                        domainIdentifier:(nullable NSString *)domainIdentifier
                            attributeSet:(CSSearchableItemAttributeSet *)attributeSet;

@property (copy) NSString *uniqueIdentifier;
@property (copy, nullable) NSString *domainIdentifier;
@property (copy, null_resettable) NSDate *expirationDate;
@property (strong) CSSearchableItemAttributeSet *attributeSet;
@property (assign) BOOL isUpdate API_AVAILABLE(macos(14.0));

@end

NS_ASSUME_NONNULL_END

#endif
