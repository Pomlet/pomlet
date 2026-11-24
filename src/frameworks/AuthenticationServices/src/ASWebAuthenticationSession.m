/* Darling's system-browser session bridge. Authentication data stays on the
 * private socket, never in logs or process arguments. */
#import <AuthenticationServices/ASWebAuthenticationSession.h>
#import <CoreFoundation/CoreFoundation.h>
#import <objc/runtime.h>
#include <libkern/OSByteOrder.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/un.h>
#include <fcntl.h>
#include <unistd.h>
#include <errno.h>
#include <string.h>
#include <stdlib.h>

NSString * const ASWebAuthenticationSessionErrorDomain =
    @"com.apple.AuthenticationServices.WebAuthenticationSession";

enum { ASIdle, ASPending, ASFinished, ASCancelled };
enum { ASStart = 1, ASStarted = 101, ASComplete = 102 };
static const NSUInteger ASMaximumPayload = 128 * 1024;
static const uint32_t ASRequestIdentifier = 1;

@interface ASWebAuthenticationSession (NativeSession)
- (void)_nativeFrame:(uint32_t)opcode data:(NSData *)data;
- (void)_nativeUnavailable;
@end

@interface _ASNativeSessionTransport : NSObject {
    ASWebAuthenticationSession *_owner; // Session invalidates before destruction.
    CFSocketRef _socket;
    CFRunLoopSourceRef _source;
    NSMutableData *_input, *_output;
}
- (instancetype)initWithOwner:(ASWebAuthenticationSession *)owner;
- (void)send:(uint32_t)opcode data:(NSData *)data;
- (void)invalidate;
- (void)socketReady:(CFSocketCallBackType)type;
@end

static uint32_t readU32(const void *bytes) {
    uint32_t value;
    memcpy(&value, bytes, sizeof(value));
    return OSSwapBigToHostInt32(value);
}

static const char *endpoint(void) {
    const char *path = getenv("DARLING_AUTH_SESSION_SOCKET");
    struct sockaddr_un address;
    struct stat metadata;
    if (!path || !*path || strlen(path) >= sizeof(address.sun_path) ||
        lstat(path, &metadata) || !S_ISSOCK(metadata.st_mode))
        return NULL;
    return path;
}

static BOOL validScheme(NSString *scheme) {
    if (![scheme isKindOfClass:[NSString class]])
        return NO;
    const char *text = [scheme UTF8String];
    if (!text || !*text || strlen(text) > 128 ||
        [scheme lengthOfBytesUsingEncoding:NSUTF8StringEncoding] != strlen(text) ||
        !((text[0] >= 'A' && text[0] <= 'Z') || (text[0] >= 'a' && text[0] <= 'z')))
        return NO;
    const char *allowed = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789+.-";
    if (strspn(text, allowed) != strlen(text))
        return NO;
    for (NSString *reserved in @[@"http", @"https", @"file", @"data", @"javascript", @"about"])
        if ([scheme caseInsensitiveCompare:reserved] == NSOrderedSame)
            return NO;
    return YES;
}

static void socketCallback(CFSocketRef socket, CFSocketCallBackType type,
    CFDataRef address, const void *data, void *info) {
    _ASNativeSessionTransport *transport = [(id)info retain];
    [transport socketReady:type];
    [transport release];
}

@implementation _ASNativeSessionTransport
- (instancetype)initWithOwner:(ASWebAuthenticationSession *)owner {
    if (!(self = [super init]))
        return nil;
    const char *path = endpoint();
    if (!path) {
        [self release];
        return nil;
    }
    int fd = socket(AF_UNIX, SOCK_STREAM, 0);
    struct sockaddr_un address = {0};
    address.sun_family = AF_UNIX;
    address.sun_len = sizeof(address);
    strcpy(address.sun_path, path);
    int yes = 1;
    if (fd < 0 || setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &yes, sizeof(yes)) < 0 ||
        fcntl(fd, F_SETFD, FD_CLOEXEC) < 0 || fcntl(fd, F_SETFL, O_NONBLOCK) < 0 ||
        connect(fd, (struct sockaddr *)&address, sizeof(address)) < 0) {
        if (fd >= 0) close(fd);
        [self release];
        return nil;
    }

    _owner = owner;
    _input = [[NSMutableData alloc] init];
    _output = [[NSMutableData alloc] init];
    CFSocketContext context = {0, self, NULL, NULL, NULL};
    _socket = CFSocketCreateWithNative(NULL, fd,
        kCFSocketReadCallBack | kCFSocketWriteCallBack, socketCallback, &context);
    if (!_socket) {
        close(fd);
        [self release];
        return nil;
    }
    CFSocketSetSocketFlags(_socket, kCFSocketCloseOnInvalidate |
        kCFSocketAutomaticallyReenableReadCallBack);
    _source = CFSocketCreateRunLoopSource(NULL, _socket, 0);
    if (!_source) {
        [self release];
        return nil;
    }
    CFRunLoopAddSource(CFRunLoopGetMain(), _source, kCFRunLoopCommonModes);
    CFSocketDisableCallBacks(_socket, kCFSocketWriteCallBack);
    return self;
}

- (void)invalidate {
    _owner = nil;
    if (_socket) {
        CFSocketInvalidate(_socket);
        CFRelease(_socket);
        _socket = NULL;
    }
    if (_source) {
        CFRelease(_source);
        _source = NULL;
    }
    [_input setLength:0];
    [_output setLength:0];
}

- (void)dealloc {
    [self invalidate];
    [_input release];
    [_output release];
    [super dealloc];
}

- (void)fail {
    ASWebAuthenticationSession *owner = [_owner retain];
    [self invalidate];
    [owner _nativeUnavailable];
    [owner release];
}

- (void)send:(uint32_t)opcode data:(NSData *)data {
    if (!_socket)
        return;
    NSUInteger length = [data length];
    if (length > ASMaximumPayload || [_output length] + length + 12 > ASMaximumPayload + 12) {
        [self fail];
        return;
    }
    uint32_t header[] = {OSSwapHostToBigInt32(length), OSSwapHostToBigInt32(opcode),
        OSSwapHostToBigInt32(ASRequestIdentifier)};
    [_output appendBytes:header length:sizeof(header)];
    [_output appendData:data];
    CFSocketEnableCallBacks(_socket, kCFSocketWriteCallBack);
}

- (void)socketReady:(CFSocketCallBackType)type {
    ASWebAuthenticationSession *owner = [_owner retain];
    if (!_socket || !owner) {
        [owner release];
        return;
    }
    int fd = CFSocketGetNative(_socket);
    if (type == kCFSocketWriteCallBack) {
        if ([_output length]) {
            ssize_t count = send(fd, [_output bytes], [_output length], 0);
            if (count > 0)
                [_output replaceBytesInRange:NSMakeRange(0, count) withBytes:NULL length:0];
            else if (!count || (errno != EAGAIN && errno != EWOULDBLOCK && errno != EINTR))
                [self fail];
        }
        if (_socket && [_output length])
            CFSocketEnableCallBacks(_socket, kCFSocketWriteCallBack);
    } else if (type == kCFSocketReadCallBack) {
        uint8_t buffer[8192];
        for (int batch = 0; batch < 8 && _socket; ++batch) {
            ssize_t count = recv(fd, buffer, sizeof(buffer), 0);
            if (count > 0)
                [_input appendBytes:buffer length:count];
            else {
                if (!count || (errno != EAGAIN && errno != EWOULDBLOCK && errno != EINTR))
                    [self fail];
                break;
            }
            while (_socket && [_input length] >= 12) {
                const uint8_t *bytes = [_input bytes];
                uint32_t length = readU32(bytes), opcode = readU32(bytes + 4);
                if (length > ASMaximumPayload || readU32(bytes + 8) != ASRequestIdentifier) {
                    [self fail];
                    break;
                }
                if ([_input length] < length + 12)
                    break;
                NSData *payload = [NSData dataWithBytes:bytes + 12 length:length];
                [_input replaceBytesInRange:NSMakeRange(0, length + 12) withBytes:NULL length:0];
                [owner _nativeFrame:opcode data:payload];
            }
            if ([_input length] > ASMaximumPayload + 12) {
                [self fail];
                break;
            }
        }
    }
    [owner release];
}
@end

@implementation ASWebAuthenticationSession
- (instancetype)initWithURL:(NSURL *)URL callbackURLScheme:(NSString *)scheme
         completionHandler:(ASWebAuthenticationSessionCompletionHandler)completion {
    if (!(self = [super init]))
        return nil;
    if (!completion || ![URL isKindOfClass:[NSURL class]] || !validScheme(scheme)) {
        [self release];
        return nil;
    }
    NSData *data = [[URL absoluteString] dataUsingEncoding:NSUTF8StringEncoding];
    if (![[[URL scheme] lowercaseString] isEqualToString:@"https"] ||
        ![[URL host] length] || [URL user] || [URL password] ||
        !data || [data length] > ASMaximumPayload - 148 ||
        memchr([data bytes], 0, [data length])) {
        [self release];
        return nil;
    }
    _URL = [URL copy];
    _callbackURLScheme = [scheme copy];
    _completionHandler = [completion copy];
    return self;
}

- (id<ASWebAuthenticationPresentationContextProviding>)presentationContextProvider {
    return objc_loadWeak(&_presentationContextProvider);
}

- (void)setPresentationContextProvider:(id<ASWebAuthenticationPresentationContextProviding>)provider {
    objc_storeWeak(&_presentationContextProvider, provider);
}

- (BOOL)prefersEphemeralWebBrowserSession { return _prefersEphemeralWebBrowserSession; }
- (void)setPrefersEphemeralWebBrowserSession:(BOOL)ephemeral {
    if (_state == ASIdle) _prefersEphemeralWebBrowserSession = ephemeral;
}

- (NSWindow *)_anchor {
    id provider = [objc_loadWeak(&_presentationContextProvider) retain];
    id anchor = nil;
    if ([provider respondsToSelector:@selector(presentationAnchorForWebAuthenticationSession:)])
        anchor = [[provider presentationAnchorForWebAuthenticationSession:self] retain];
    [provider release];
    if (![anchor isKindOfClass:[NSWindow class]]) {
        [anchor release];
        return nil;
    }
    return [anchor autorelease];
}

- (BOOL)_canBegin {
    return _URL && _callbackURLScheme && _completionHandler &&
        _state == ASIdle && [NSThread isMainThread] &&
        !_prefersEphemeralWebBrowserSession && endpoint();
}

- (BOOL)canStart {
    // The presentation delegate may synchronously cancel or change the session.
    return [self _canBegin] && [self _anchor] != nil && [self _canBegin];
}

- (BOOL)start {
    if (![self _canBegin])
        return NO;
    NSWindow *anchor = [self _anchor];
    if (!anchor || ![self _canBegin])
        return NO;
    _transport = [[_ASNativeSessionTransport alloc] initWithOwner:self];
    if (!_transport)
        return NO;
    _state = ASPending;

    NSData *URL = [[_URL absoluteString] dataUsingEncoding:NSUTF8StringEncoding];
    NSData *scheme = [_callbackURLScheme dataUsingEncoding:NSUTF8StringEncoding];
    uint32_t fields[] = {OSSwapHostToBigInt32(1), 0,
        OSSwapHostToBigInt32((uint32_t)[anchor windowNumber]),
        OSSwapHostToBigInt32([URL length]), OSSwapHostToBigInt32([scheme length])};
    NSMutableData *payload = [NSMutableData dataWithBytes:fields length:sizeof(fields)];
    [payload appendData:URL];
    [payload appendData:scheme];
    [_transport send:ASStart data:payload];
    return YES;
}

- (void)_finishWithURL:(NSURL *)URL error:(NSError *)error {
    if (_state != ASPending)
        return;
    _state = ASFinished;
    [_transport invalidate];
    [_transport release];
    _transport = nil;
    ASWebAuthenticationSessionCompletionHandler completion = [_completionHandler copy];
    [_completionHandler release];
    _completionHandler = nil;
    if (completion) completion(URL, error);
    [completion release];
}

- (void)_nativeUnavailable {
    [self _finishWithURL:nil error:[NSError errorWithDomain:ASWebAuthenticationSessionErrorDomain
        code:ASWebAuthenticationSessionErrorCodeCanceledLogin userInfo:nil]];
}

- (void)_nativeFrame:(uint32_t)opcode data:(NSData *)data {
    if (_state != ASPending)
        return;
    if ([data length] < 4) {
        [self _nativeUnavailable];
        return;
    }
    uint32_t status = readU32([data bytes]);
    if (opcode == ASStarted && [data length] == 4 && !_accepted) {
        if (status == 0) _accepted = YES;
        else [self _nativeUnavailable];
        return;
    }
    if (opcode != ASComplete || !_accepted || status > 1 || (status == 1 && [data length] != 4)) {
        [self _nativeUnavailable];
        return;
    }
    if (status == 1) {
        [self _nativeUnavailable];
        return;
    }
    NSData *bytes = [data subdataWithRange:NSMakeRange(4, [data length] - 4)];
    if (memchr([bytes bytes], 0, [bytes length])) {
        [self _nativeUnavailable];
        return;
    }
    NSString *text = [[[NSString alloc] initWithData:bytes encoding:NSUTF8StringEncoding] autorelease];
    NSURL *URL = text ? [NSURL URLWithString:text] : nil;
    if (!URL || ![[URL scheme] length] ||
        [[URL scheme] caseInsensitiveCompare:_callbackURLScheme] != NSOrderedSame) {
        [self _nativeUnavailable];
        return;
    }
    [self _finishWithURL:URL error:nil];
}

- (void)cancel {
    if (_state == ASFinished || _state == ASCancelled)
        return;
    _state = ASCancelled;
    // Disconnect cancels the host request even if START is only partly sent.
    [_transport invalidate];
    [_transport release];
    _transport = nil;
    [_completionHandler release];
    _completionHandler = nil;
}

- (void)dealloc {
    [self cancel];
    objc_storeWeak(&_presentationContextProvider, nil);
    [_URL release];
    [_callbackURLScheme release];
    [super dealloc];
}
@end
