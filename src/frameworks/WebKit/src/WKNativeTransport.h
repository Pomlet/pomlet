/* Private transport shared by views and website-data-store leases. */
#ifndef WK_NATIVE_TRANSPORT_H
#define WK_NATIVE_TRANSPORT_H
#include <sys/socket.h>
#include <sys/un.h>
#include <fcntl.h>
#include <unistd.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <stdio.h>
#import <WebKit/WKWebsiteDataStore.h>
#import <CoreFoundation/CoreFoundation.h>

@interface NSObject (WKNativeTransportOwner)
- (void)_nativeFrame:(uint32_t)opcode identifier:(uint32_t)identifier data:(NSData *)data;
- (void)_nativeUnavailable;
@end

@interface _WKNativeBridge : NSObject {
    id _owner; // Non-owning; owners invalidate the bridge before destruction.
    CFSocketRef _socket;
    CFRunLoopSourceRef _source;
    NSMutableData *_input, *_output;
}
- (instancetype)initWithOwner:(id)owner;
- (instancetype)initWithOwner:(id)owner parent:(uint32_t)parent size:(NSSize)size;
- (void)send:(uint32_t)opcode identifier:(uint32_t)identifier data:(NSData *)data;
- (void)invalidate;
- (void)socketReady:(CFSocketCallBackType)type;
@end

static int WKNativeConnect(void) {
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

/* Opt-in stub diagnostics contain code identifiers only, never arguments. */
static void WKNativeLogIdentifier(id receiver, SEL selector, unsigned *records) {
    const char *path = getenv("DARLING_WEBVIEW_SELECTOR_LOG");
    if (!path)
        return;
    if (__sync_fetch_and_add(records, 1) >= 64)
        return;
    const char *name = [NSStringFromSelector(selector) UTF8String];
    const char *type = [NSStringFromClass([receiver class]) UTF8String];
    if (!name || !type || strlen(name) > 180 || strlen(type) > 80)
        return;
    const char *allowed = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_:";
    if (strspn(name, allowed) != strlen(name) || strspn(type, allowed) != strlen(type))
        return;
    int fd = open(path, O_WRONLY | O_APPEND | O_CREAT | O_NOFOLLOW | O_CLOEXEC, 0600);
    if (fd < 0)
        return;
    struct stat metadata;
    if (!fstat(fd, &metadata) && S_ISREG(metadata.st_mode) && metadata.st_uid == geteuid() && !(metadata.st_mode & 077)) {
        char line[264];
        int length = snprintf(line, sizeof(line), "%s %s\n", type, name);
        if (length > 0 && length < sizeof(line)) {
            (void)write(fd, line, length);
        }
    }
    close(fd);
}

static void WKNativeLogMethod(id receiver, SEL selector) {
    static unsigned records;
    WKNativeLogIdentifier(receiver, selector, &records);
}

static void WKNativeLogInvocation(id receiver, NSInvocation *invocation) {
    static unsigned records;
    WKNativeLogIdentifier(receiver, invocation.selector, &records);
}

@interface WKWebsiteDataStore (NativeTransport)
- (BOOL)_ensureNativeLease;
- (uint64_t)_nativeIdentifier;
@end
#endif
