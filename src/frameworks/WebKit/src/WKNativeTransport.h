/* The socket transport to the native web view helper named by DARLING_WEBVIEW_SOCKET. */
#ifndef WK_NATIVE_TRANSPORT_H
#define WK_NATIVE_TRANSPORT_H
#include <sys/socket.h>
#include <sys/un.h>
#include <fcntl.h>
#include <unistd.h>
#include <stdlib.h>
#include <string.h>
#include <libkern/OSByteOrder.h>
#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>

@protocol _WKNativeBridgeOwner <NSObject>
- (void)_nativeFrame:(uint32_t)opcode identifier:(uint32_t)identifier data:(NSData *)data;
- (void)_nativeUnavailable;
@end

// Frames are a big-endian length, opcode and identifier followed by the payload.
@interface _WKNativeBridge : NSObject {
    id <_WKNativeBridgeOwner> _owner; // Non-owning; owners invalidate the bridge before destruction.
    CFSocketRef _socket;
    CFRunLoopSourceRef _source;
    NSMutableData *_input, *_output;
}
- (instancetype)initWithOwner:(id <_WKNativeBridgeOwner>)owner;
- (void)send:(uint32_t)opcode identifier:(uint32_t)identifier data:(NSData *)data;
- (void)invalidate;
- (void)socketReady:(CFSocketCallBackType)type;
@end

// The storage behind a WKWebsiteDataStore while a view or a removal uses it.
@interface _WKNativeWebsiteDataStoreBackend : NSObject {
    BOOL _persistent;
    uint64_t _identifier;
    int _lease;
}
@property (nonatomic, readonly, getter=isPersistent) BOOL persistent;
@property (nonatomic, readonly) uint64_t identifier;
// Keeps one connection open that holds the store alive in the helper.
- (BOOL)ensureLease;
@end

static __attribute__((unused)) uint32_t WKNativeReadU32(const void *data) {
    uint32_t value;
    memcpy(&value, data, sizeof(value));
    return OSSwapBigToHostInt32(value);
}

static __attribute__((unused)) int WKNativeConnect(void) {
    const char *endpoint = getenv("DARLING_WEBVIEW_SOCKET");
    struct sockaddr_un address = {0};
    if (!endpoint || strlen(endpoint) >= sizeof(address.sun_path))
        return -1;
    int fd = socket(AF_UNIX, SOCK_STREAM, 0);
    if (fd < 0)
        return -1;
    int yes = 1;
    address.sun_family = AF_UNIX;
    address.sun_len = sizeof(address);
    strcpy(address.sun_path, endpoint);
    if (setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &yes, sizeof(yes)) < 0 ||
        fcntl(fd, F_SETFD, FD_CLOEXEC) < 0 ||
        fcntl(fd, F_SETFL, O_NONBLOCK) < 0 ||
        connect(fd, (struct sockaddr *)&address, sizeof(address)) < 0) {
        close(fd);
        return -1;
    }
    return fd;
}

#endif
