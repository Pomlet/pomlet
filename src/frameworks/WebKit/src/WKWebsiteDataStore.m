/*
 This file is part of Darling.

 Copyright (C) 2017 Lubos Dolezel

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

#import <WebKit/WKWebsiteDataStore.h>
#import <dispatch/dispatch.h>
#include "WKNativeTransport.h"
#include "../../../native/webview/protocol.h"
#include <libkern/OSByteOrder.h>
#include <errno.h>
#include <math.h>

NSString * const WKWebsiteDataTypeServiceWorkerRegistrations = @"WKWebsiteDataTypeServiceWorkerRegistrations";

/* The initial retain keeps an asynchronous operation alive through its reply.
 * The bridge owns no reference back to its receiver. */
__attribute__((visibility("hidden")))
@interface _WKWebsiteDataRemoval : NSObject {
    WKWebsiteDataStore *_store;
    _WKNativeBridge *_bridge;
    void (^_completion)(void);
    BOOL _finished;
}
- (instancetype)initWithStore:(WKWebsiteDataStore *)store completion:(void (^)(void))completion;
- (void)startWithTypes:(NSSet *)types since:(NSDate *)date;
- (void)finish;
@end

@implementation _WKWebsiteDataRemoval
- (instancetype)initWithStore:(WKWebsiteDataStore *)store completion:(void (^)(void))completion {
    if ((self = [super init])) {
        _store = [store retain];
        _completion = [completion copy];
    }
    return self;
}

- (void)startWithTypes:(NSSet *)types since:(NSDate *)date {
    NSString *names[] = {WKWebsiteDataTypeMemoryCache, WKWebsiteDataTypeDiskCache,
        WKWebsiteDataTypeOfflineWebApplicationCache, WKWebsiteDataTypeCookies,
        WKWebsiteDataTypeSessionStorage, WKWebsiteDataTypeLocalStorage,
        WKWebsiteDataTypeIndexedDBDatabases, WKWebsiteDataTypeFetchCache,
        WKWebsiteDataTypeWebSQLDatabases, WKWebsiteDataTypeServiceWorkerRegistrations};
    uint32_t mask = 0;
    for (unsigned i = 0; i < sizeof(names) / sizeof(*names); ++i) {
        if ([types containsObject:names[i]]) mask |= 1u << i;
    }
    NSTimeInterval seconds = date ? [date timeIntervalSince1970] : 0;
    if (!mask || !isfinite(seconds) || seconds > [[NSDate date] timeIntervalSince1970]) {
        [self finish];
        return;
    }
    if (![_store _ensureNativeLease] || !(_bridge = [[_WKNativeBridge alloc] initWithOwner:self])) {
        [self _nativeUnavailable];
        return;
    }
    uint64_t identifier = [_store _nativeIdentifier];
    uint32_t lease[] = {OSSwapHostToBigInt32(DW_VERSION), OSSwapHostToBigInt32(_store.isPersistent),
        OSSwapHostToBigInt32(identifier >> 32), OSSwapHostToBigInt32(identifier)};
    [_bridge send:DW_STORE_OPEN identifier:0 data:[NSData dataWithBytes:lease length:sizeof(lease)]];
    uint64_t micros = seconds > 0 ? (uint64_t)(seconds * 1000000) : 0;
    uint32_t request[] = {OSSwapHostToBigInt32(mask), OSSwapHostToBigInt32(micros >> 32),
        OSSwapHostToBigInt32(micros)};
    [_bridge send:DW_STORE_CLEAR identifier:1 data:[NSData dataWithBytes:request length:sizeof(request)]];
}

- (void)_nativeFrame:(uint32_t)opcode identifier:(uint32_t)identifier data:(NSData *)data {
    uint32_t outcome = 1;
    if (opcode == DW_STORE_CLEARED && identifier == 1 && data.length == 4) {
        memcpy(&outcome, data.bytes, 4);
        outcome = OSSwapBigToHostInt32(outcome);
    }
    if (outcome) NSLog(@"Website data removal did not complete (status %u)", outcome);
    [self finish];
}

- (void)_nativeUnavailable {
    NSLog(@"Website data removal transport unavailable");
    [self finish];
}

- (void)finish {
    if (_finished) return;
    _finished = YES;
    [_bridge invalidate];
    CFRunLoopPerformBlock(CFRunLoopGetMain(), kCFRunLoopCommonModes, ^{
        @try {
            if (_completion) _completion();
        } @finally {
            [self release];
        }
    });
    CFRunLoopWakeUp(CFRunLoopGetMain());
}

- (void)dealloc {
    [_bridge invalidate];
    [_bridge release];
    [_store release];
    [_completion release];
    [super dealloc];
}
@end

@interface WKWebsiteDataStore ()
- (instancetype)initWithPersistence:(BOOL)persistent;
@end

@implementation WKWebsiteDataStore

@synthesize persistent = _persistent;

+ (WKWebsiteDataStore *)defaultDataStore {
    static WKWebsiteDataStore *store;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        store = [[WKWebsiteDataStore alloc] initWithPersistence:YES];
    });
    return store;
}

+ (WKWebsiteDataStore *)nonPersistentDataStore {
    return [[[WKWebsiteDataStore alloc] initWithPersistence:NO] autorelease];
}

+ (NSSet *)allWebsiteDataTypes {
    return [NSSet setWithObjects:WKWebsiteDataTypeMemoryCache, WKWebsiteDataTypeDiskCache,
        WKWebsiteDataTypeOfflineWebApplicationCache, WKWebsiteDataTypeCookies,
        WKWebsiteDataTypeSessionStorage, WKWebsiteDataTypeLocalStorage,
        WKWebsiteDataTypeIndexedDBDatabases, WKWebsiteDataTypeFetchCache,
        WKWebsiteDataTypeWebSQLDatabases, WKWebsiteDataTypeServiceWorkerRegistrations, nil];
}

- (void)removeDataOfTypes:(NSSet *)dataTypes modifiedSince:(NSDate *)date completionHandler:(void (^)(void))completionHandler {
    _WKWebsiteDataRemoval *operation = [[_WKWebsiteDataRemoval alloc] initWithStore:self completion:completionHandler];
    NSSet *types = [dataTypes copy];
    NSDate *since = [date copy];
    CFRunLoopPerformBlock(CFRunLoopGetMain(), kCFRunLoopCommonModes, ^{
        [operation startWithTypes:types since:since];
    });
    [types release];
    [since release];
    CFRunLoopWakeUp(CFRunLoopGetMain());
}

- (instancetype)initWithPersistence:(BOOL)persistent {
    if ((self = [super init])) {
        _persistent = persistent;
        _nativeLease = -1;
        if (!persistent) {
            static uint64_t nextIdentifier;
            @synchronized([WKWebsiteDataStore class]) {
                _nativeIdentifier = ++nextIdentifier;
            }
        }
    }
    return self;
}

- (uint64_t)_nativeIdentifier {
    return _nativeIdentifier;
}

- (BOOL)_ensureNativeLease {
    @synchronized(self) {
        if (_nativeLease >= 0) {
            char unused;
            ssize_t available = recv(_nativeLease, &unused, 1, MSG_PEEK);
            if (available < 0 && (errno == EAGAIN || errno == EWOULDBLOCK))
                return YES;
            close(_nativeLease);
            _nativeLease = -1;
        }
        int fd = WKNativeConnect();
        if (fd < 0)
            return NO;
        uint32_t frame[] = {OSSwapHostToBigInt32(16), OSSwapHostToBigInt32(DW_STORE_OPEN), 0,
            OSSwapHostToBigInt32(DW_VERSION), OSSwapHostToBigInt32(_persistent),
            OSSwapHostToBigInt32(_nativeIdentifier >> 32), OSSwapHostToBigInt32(_nativeIdentifier)};
        if (send(fd, frame, sizeof(frame), 0) != sizeof(frame)) {
            close(fd);
            return NO;
        }
        _nativeLease = fd;
        return YES;
    }
}

- (void)dealloc {
    if (_nativeLease >= 0)
        close(_nativeLease);
    [super dealloc];
}

+ (BOOL)supportsSecureCoding {
    return YES;
}

- (instancetype)initWithCoder:(NSCoder *)coder {
    BOOL persistent = ![coder containsValueForKey:@"WKPersistent"] ||
        [coder decodeBoolForKey:@"WKPersistent"];
    return [self initWithPersistence:persistent];
}

- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeBool:_persistent forKey:@"WKPersistent"];
}

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector {
    return [super methodSignatureForSelector:aSelector] ?:
        [NSMethodSignature signatureWithObjCTypes: "v@:"];
}

- (void)forwardInvocation:(NSInvocation *)anInvocation {
    WKNativeLogInvocation(self, anInvocation);
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
}

@end
