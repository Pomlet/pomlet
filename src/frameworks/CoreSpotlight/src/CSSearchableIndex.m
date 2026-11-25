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

#import <CoreSpotlight/CSSearchableIndex.h>
#import <objc/runtime.h>

// The documentation gives the symbol but not its string value; the symbol name is used.
NSErrorDomain const CSIndexErrorDomain = @"CSIndexErrorDomain";

// Darling has no Spotlight search, so the index keeps nothing: every index or delete request
// completes asynchronously, exactly once, without an error, as on a Mac whose Spotlight never returns the
// items. Failing them instead made clients retry at once and forever (Word's main indexing loop).
// A request neither reads its arguments nor retains the index. Test: tests/src/corespotlight_index_requests.m
static void CSCompleteRequest(void (^completionHandler)(NSError *))
{
    if (completionHandler == nil) {
        return;
    }

    dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{
        @autoreleasepool {
            completionHandler(nil);
        }
    });
}

@implementation CSSearchableIndex

+ (BOOL)isIndexingAvailable
{
    return YES;
}

+ (instancetype)defaultSearchableIndex
{
    static CSSearchableIndex *index;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        index = [[CSSearchableIndex alloc] init];
    });
    return index;
}

- (instancetype)initWithName:(NSString *)name
{
    return [self initWithName:name protectionClass:nil];
}

- (instancetype)initWithName:(NSString *)name protectionClass:(NSString *)protectionClass
{
    if ((self = [super init])) {
        _name = [name copy];
        _protectionClass = [protectionClass copy];
    }
    return self;
}

- (void)dealloc
{
    objc_storeWeak(&_indexDelegate, nil);
    [_name release];
    [_protectionClass release];
    [super dealloc];
}

- (id<CSSearchableIndexDelegate>)indexDelegate
{
    return objc_loadWeak(&_indexDelegate);
}

- (void)setIndexDelegate:(id<CSSearchableIndexDelegate>)indexDelegate
{
    objc_storeWeak(&_indexDelegate, indexDelegate);
}

- (void)indexSearchableItems:(NSArray<CSSearchableItem *> *)items completionHandler:(void (^)(NSError *))completionHandler
{
    CSCompleteRequest(completionHandler);
}

- (void)deleteSearchableItemsWithIdentifiers:(NSArray<NSString *> *)identifiers completionHandler:(void (^)(NSError *))completionHandler
{
    CSCompleteRequest(completionHandler);
}

- (void)deleteSearchableItemsWithDomainIdentifiers:(NSArray<NSString *> *)domainIdentifiers completionHandler:(void (^)(NSError *))completionHandler
{
    CSCompleteRequest(completionHandler);
}

- (void)deleteAllSearchableItemsWithCompletionHandler:(void (^)(NSError *))completionHandler
{
    CSCompleteRequest(completionHandler);
}

@end
