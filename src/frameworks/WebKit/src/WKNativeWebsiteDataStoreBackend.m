/*
 website data stores backed by the native web view helper.
 Built with manual reference counting.
*/

#import <WebKit/WKWebsiteDataStore.h>
#import "WKWebViewBackend.h"
#import "WKNativeTransport.h"
#include "../../../native/webview/protocol.h"
#include <errno.h>
#include <math.h>

#if __LP64__

@interface _WKNativeWebsiteDataStoreBackend () <WKWebsiteDataStoreBackend>
@end

// The initial retain keeps an asynchronous removal alive through its reply.
// The bridge owns no reference back to it.
__attribute__((visibility("hidden")))
@interface _WKWebsiteDataRemoval : NSObject <_WKNativeBridgeOwner> {
    _WKNativeWebsiteDataStoreBackend *_store;
    _WKNativeBridge *_bridge;
    void (^_completion)(void);
    BOOL _finished;
}
- (instancetype)initWithStore:(_WKNativeWebsiteDataStoreBackend *)store completion:(void (^)(void))completion;
- (void)startWithTypes:(NSSet *)types since:(NSDate *)date;
- (void)finish;
@end

@implementation _WKWebsiteDataRemoval

- (instancetype)initWithStore:(_WKNativeWebsiteDataStoreBackend *)store completion:(void (^)(void))completion {
    if ((self = [super init])) {
        _store = [store retain];
        _completion = [completion copy];
    }
    return self;
}

- (void)startWithTypes:(NSSet *)types since:(NSDate *)date {
    // Bit i of the helper's type mask is names[i].
    NSString *names[] = {WKWebsiteDataTypeMemoryCache, WKWebsiteDataTypeDiskCache,
        WKWebsiteDataTypeOfflineWebApplicationCache, WKWebsiteDataTypeCookies,
        WKWebsiteDataTypeSessionStorage, WKWebsiteDataTypeLocalStorage,
        WKWebsiteDataTypeIndexedDBDatabases, WKWebsiteDataTypeFetchCache,
        WKWebsiteDataTypeWebSQLDatabases, WKWebsiteDataTypeServiceWorkerRegistrations};
    uint32_t mask = 0;
    for (unsigned i = 0; i < sizeof(names) / sizeof(*names); ++i) {
        if ([types containsObject:names[i]])
            mask |= 1u << i;
    }

    NSTimeInterval seconds = date ? [date timeIntervalSince1970] : 0;
    if (!mask || !isfinite(seconds) || seconds > [[NSDate date] timeIntervalSince1970]) {
        [self finish];
        return;
    }

    if (![_store ensureLease] || !(_bridge = [[_WKNativeBridge alloc] initWithOwner:self])) {
        [self _nativeUnavailable];
        return;
    }

    uint64_t identifier = [_store identifier];
    uint32_t lease[] = {OSSwapHostToBigInt32(DW_VERSION), OSSwapHostToBigInt32([_store isPersistent]),
        OSSwapHostToBigInt32(identifier >> 32), OSSwapHostToBigInt32(identifier)};
    [_bridge send:DW_STORE_OPEN identifier:0 data:[NSData dataWithBytes:lease length:sizeof(lease)]];

    uint64_t micros = seconds > 0 ? (uint64_t)(seconds * 1000000) : 0;
    uint32_t request[] = {OSSwapHostToBigInt32(mask), OSSwapHostToBigInt32(micros >> 32),
        OSSwapHostToBigInt32(micros)};
    [_bridge send:DW_STORE_CLEAR identifier:1 data:[NSData dataWithBytes:request length:sizeof(request)]];
}

- (void)_nativeFrame:(uint32_t)opcode identifier:(uint32_t)identifier data:(NSData *)data {
    uint32_t outcome = 1;
    if (opcode == DW_STORE_CLEARED && identifier == 1 && data.length == 4)
        outcome = WKNativeReadU32(data.bytes);

    if (outcome)
        NSLog(@"Website data removal did not complete (status %u)", outcome);
    [self finish];
}

- (void)_nativeUnavailable {
    NSLog(@"Website data removal transport unavailable");
    [self finish];
}

- (void)finish {
    if (_finished)
        return;
    _finished = YES;
    [_bridge invalidate];

    CFRunLoopPerformBlock(CFRunLoopGetMain(), kCFRunLoopCommonModes, ^{
        @try {
            if (_completion)
                _completion();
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

@implementation _WKNativeWebsiteDataStoreBackend

@synthesize persistent = _persistent;
@synthesize identifier = _identifier;

+ (void)load {
    if (getenv("DARLING_WEBVIEW_SOCKET"))
        [WKWebsiteDataStore _setBackendClass:self];
}

- (instancetype)initPersistent:(BOOL)persistent identifier:(uint64_t)identifier {
    if ((self = [super init])) {
        _persistent = persistent;
        _identifier = identifier;
        _lease = -1;
    }
    return self;
}

- (BOOL)ensureLease {
    @synchronized (self) {
        if (_lease >= 0) {
            char unused;
            ssize_t available = recv(_lease, &unused, 1, MSG_PEEK);
            if (available < 0 && (errno == EAGAIN || errno == EWOULDBLOCK))
                return YES;
            close(_lease);
            _lease = -1;
        }

        int fd = WKNativeConnect();
        if (fd < 0)
            return NO;

        uint32_t frame[] = {OSSwapHostToBigInt32(16), OSSwapHostToBigInt32(DW_STORE_OPEN), 0,
            OSSwapHostToBigInt32(DW_VERSION), OSSwapHostToBigInt32(_persistent),
            OSSwapHostToBigInt32(_identifier >> 32), OSSwapHostToBigInt32(_identifier)};
        if (send(fd, frame, sizeof(frame), 0) != sizeof(frame)) {
            close(fd);
            return NO;
        }
        _lease = fd;
        return YES;
    }
}

- (void)removeDataOfTypes:(NSSet<NSString *> *)dataTypes modifiedSince:(NSDate *)date completionHandler:(void (^)(void))completionHandler {
    _WKWebsiteDataRemoval *operation = [[_WKWebsiteDataRemoval alloc] initWithStore:self completion:completionHandler];
    NSSet *types = [[dataTypes copy] autorelease];
    NSDate *since = [[date copy] autorelease];
    CFRunLoopPerformBlock(CFRunLoopGetMain(), kCFRunLoopCommonModes, ^{
        [operation startWithTypes:types since:since];
    });
    CFRunLoopWakeUp(CFRunLoopGetMain());
}

- (void)dealloc {
    if (_lease >= 0)
        close(_lease);
    [super dealloc];
}

@end

#endif
