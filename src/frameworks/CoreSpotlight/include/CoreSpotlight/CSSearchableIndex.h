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

#ifndef _CSSEARCHABLEINDEX_H_
#define _CSSEARCHABLEINDEX_H_

#import <Foundation/Foundation.h>
#import <CoreSpotlight/CSSearchableItem.h>

NS_ASSUME_NONNULL_BEGIN

extern NSErrorDomain const CSIndexErrorDomain API_AVAILABLE(macos(10.13));

// The values are the ones the macOS 26 SDK headers declare.
typedef NS_ERROR_ENUM(CSIndexErrorDomain, CSIndexErrorCode) {
    CSIndexErrorCodeUnknownError = -1,
    CSIndexErrorCodeIndexUnavailableError = -1000,
    CSIndexErrorCodeInvalidItemError = -1001,
    CSIndexErrorCodeInvalidClientStateError = -1002,
    CSIndexErrorCodeRemoteConnectionError = -1003,
    CSIndexErrorCodeQuotaExceeded = -1004,
    CSIndexErrorCodeIndexingUnsupported = -1005,
    CSIndexErrorCodeMismatchedClientState = -1006,
} API_AVAILABLE(macos(10.13));

@protocol CSSearchableIndexDelegate;

// The SDK types protectionClass as NSFileProtectionType, a typedef of NSString * that Darling's Foundation
// lacks. The instance variables are declared here because the i386 slice uses the legacy Objective-C runtime.
API_AVAILABLE(macos(10.13))
@interface CSSearchableIndex : NSObject {
@private
    NSString *_name;
    NSString *_protectionClass;
    id _indexDelegate;
}

@property (weak, nullable) id<CSSearchableIndexDelegate> indexDelegate;

+ (BOOL)isIndexingAvailable;
+ (instancetype)defaultSearchableIndex;

- (instancetype)initWithName:(NSString *)name;
- (instancetype)initWithName:(NSString *)name protectionClass:(nullable NSString *)protectionClass;

- (void)indexSearchableItems:(NSArray<CSSearchableItem *> *)items
           completionHandler:(void (^ _Nullable)(NSError * _Nullable error))completionHandler;
- (void)deleteSearchableItemsWithIdentifiers:(NSArray<NSString *> *)identifiers
                           completionHandler:(void (^ _Nullable)(NSError * _Nullable error))completionHandler;
- (void)deleteSearchableItemsWithDomainIdentifiers:(NSArray<NSString *> *)domainIdentifiers
                                 completionHandler:(void (^ _Nullable)(NSError * _Nullable error))completionHandler;
- (void)deleteAllSearchableItemsWithCompletionHandler:(void (^ _Nullable)(NSError * _Nullable error))completionHandler;

@end

API_AVAILABLE(macos(10.13))
@protocol CSSearchableIndexDelegate <NSObject>

@required
- (void)searchableIndex:(CSSearchableIndex *)searchableIndex
    reindexAllSearchableItemsWithAcknowledgementHandler:(void (^)(void))acknowledgementHandler;
- (void)searchableIndex:(CSSearchableIndex *)searchableIndex
    reindexSearchableItemsWithIdentifiers:(NSArray<NSString *> *)identifiers
                   acknowledgementHandler:(void (^)(void))acknowledgementHandler;

@end

NS_ASSUME_NONNULL_END

#endif
