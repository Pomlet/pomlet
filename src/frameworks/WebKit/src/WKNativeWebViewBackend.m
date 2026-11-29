/*
 a WKWebView backend that renders through the native web view helper
 named by DARLING_WEBVIEW_SOCKET, drawing into a child window of the view's window.
 Built with manual reference counting.
*/

#import <WebKit/WKWebView.h>
#import <WebKit/WKNavigationAction.h>
#import <WebKit/WKNavigationResponse.h>
#import <AppKit/NSWindow.h>
#import "WKWebViewBackend.h"
#import "WKNativeTransport.h"
#import "WKNativeDiagnostics.h"
#include "../../../native/webview/protocol.h"
#include <errno.h>
#include <limits.h>

#if __LP64__

// Wayland subwindows report their toplevel to a helper that shows its own window (WaylandSubWindow.h).
@interface CGSubWindow (NativeToplevel)
- (void)setToplevelHandler:(void (^)(NSString *handle, BOOL mapped))handler;
@end

@interface WKNavigationAction (NativeTransport)
- (instancetype)_initWithRequest:(NSURLRequest *)request type:(WKNavigationType)type;
@end

@interface WKNavigationResponse (NativeTransport)
- (instancetype)_initWithResponse:(NSURLResponse *)response mainFrame:(BOOL)mainFrame canShow:(BOOL)canShow;
@end

static CGSubWindow *createParkedSubwindow(NSRect frame) {
    NSWindow *host = [[NSWindow alloc] initWithContentRect:frame
        styleMask:NSBorderlessWindowMask backing:NSBackingStoreBuffered defer:YES];
    // Realize a surface without ordering it or making it key.
    (void)[host windowNumber];
    CGSubWindow *subwindow = [[host _createSubWindowWithFrame:frame] retain];
    if (![subwindow respondsToSelector:@selector(moveToWindow:frame:)] ||
            ![subwindow moveToWindow:nil frame:NSZeroRect]) {
        [subwindow release];
        subwindow = nil;
    }
    [host release];
    return subwindow;
}

static WKNavigationAction *nativeAction(NSData *data) {
    if ([data length] < 12)
        return nil;

    const uint8_t *bytes = [data bytes];
    uint32_t type = WKNativeReadU32(bytes);
    if (type > 4 && type != UINT32_MAX)
        return nil;

    uint32_t uriLength = WKNativeReadU32(bytes + 4), methodLength = WKNativeReadU32(bytes + 8);
    NSUInteger available = [data length] - 12;
    if (!uriLength || !methodLength || uriLength > available || methodLength != available - uriLength)
        return nil;

    const uint8_t *methodBytes = bytes + 12 + uriLength;
    for (NSUInteger i = 0; i < methodLength; ++i) {
        unsigned char value = methodBytes[i];
        if (!((value >= 'A' && value <= 'Z') || (value >= 'a' && value <= 'z') ||
            (value >= '0' && value <= '9') || (value && strchr("!#$%&'*+-.^_`|~", value))))
            return nil;
    }

    NSString *string = [[[NSString alloc] initWithBytes:bytes + 12 length:uriLength
        encoding:NSUTF8StringEncoding] autorelease];
    NSURL *url = string ? [NSURL URLWithString:string] : nil;
    if (!url)
        return nil;

    NSString *method = [[[NSString alloc] initWithBytes:methodBytes length:methodLength
        encoding:NSASCIIStringEncoding] autorelease];
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    request.HTTPMethod = method;
    return [[[WKNavigationAction alloc] _initWithRequest:request type:(int32_t)type] autorelease];
}

static WKNavigationResponse *nativeResponse(NSData *data) {
    if ([data length] < 28)
        return nil;

    const uint8_t *bytes = [data bytes];
    NSUInteger available = [data length], offset = 28;
    uint32_t flags = WKNativeReadU32(bytes), status = WKNativeReadU32(bytes + 4);
    uint64_t length = ((uint64_t)WKNativeReadU32(bytes + 8) << 32) | WKNativeReadU32(bytes + 12);
    uint32_t uriLength = WKNativeReadU32(bytes + 16), mimeLength = WKNativeReadU32(bytes + 20);
    uint32_t count = WKNativeReadU32(bytes + 24);
    if (flags > 3 || count > 1024 || uriLength > available - offset || mimeLength > available - offset - uriLength)
        return nil;

    NSString *uri = [[[NSString alloc] initWithBytes:bytes + offset length:uriLength encoding:NSUTF8StringEncoding] autorelease];
    offset += uriLength;
    NSString *mime = [[[NSString alloc] initWithBytes:bytes + offset length:mimeLength encoding:NSUTF8StringEncoding] autorelease];
    offset += mimeLength;
    NSURL *url = uri ? [NSURL URLWithString:uri] : nil;
    if (!url || !mime)
        return nil;

    NSMutableDictionary *headers = [NSMutableDictionary dictionary];
    for (uint32_t i = 0; i < count; ++i) {
        if (available - offset < 8)
            return nil;
        uint32_t nameLength = WKNativeReadU32(bytes + offset), valueLength = WKNativeReadU32(bytes + offset + 4);
        offset += 8;
        if (!nameLength || nameLength > available - offset || valueLength > available - offset - nameLength)
            return nil;

        NSString *name = [[[NSString alloc] initWithBytes:bytes + offset length:nameLength encoding:NSUTF8StringEncoding] autorelease];
        offset += nameLength;
        NSString *value = [[[NSString alloc] initWithBytes:bytes + offset length:valueLength encoding:NSUTF8StringEncoding] autorelease];
        offset += valueLength;
        if (!name || !value)
            return nil;

        NSString *previous = [headers objectForKey:name];
        [headers setObject:previous ? [previous stringByAppendingFormat:@", %@", value] : value forKey:name];
    }
    if (offset != available)
        return nil;

    // WebKitURIResponse exposes no HTTP version; Foundation needs one for the status and headers.
    NSURLResponse *response = status ?
        [[[NSHTTPURLResponse alloc] initWithURL:url statusCode:status HTTPVersion:@"HTTP/1.1" headerFields:headers] autorelease] :
        [[[NSURLResponse alloc] initWithURL:url MIMEType:mime expectedContentLength:length <= LLONG_MAX ? (long long)length : -1 textEncodingName:nil] autorelease];
    return [[[WKNavigationResponse alloc] _initWithResponse:response mainFrame:(flags & 1) != 0 canShow:(flags & 2) != 0] autorelease];
}

// The payload of the load opcode for a navigation, or nil when the helper cannot load it.
static NSData *nativeLoad(WKNavigation *navigation, uint32_t *opcode) {
    NSURLRequest *request = navigation.request;
    NSData *content = navigation.contentData;
    if (content) {
        NSString *type = navigation.contentMIMEType, *encoding = navigation.contentEncodingName;
        if ((type && [type caseInsensitiveCompare:@"text/html"] != NSOrderedSame) ||
                (encoding && [encoding caseInsensitiveCompare:@"UTF-8"] != NSOrderedSame))
            return nil;

        // The helper treats an empty base like WebKit treats about:blank.
        NSString *baseString = [request.URL absoluteString];
        NSData *base = [baseString isEqualToString:@"about:blank"] ? nil : [baseString dataUsingEncoding:NSUTF8StringEncoding];
        uint32_t size = OSSwapHostToBigInt32([base length]);
        NSMutableData *data = [NSMutableData dataWithBytes:&size length:sizeof(size)];
        if (base)
            [data appendData:base];
        [data appendData:content];
        *opcode = DW_LOAD_HTML;
        return data;
    }

    if (!request.URL || (request.HTTPMethod && ![request.HTTPMethod isEqualToString:@"GET"]) ||
            [request.HTTPBody length] || request.HTTPBodyStream)
        return nil;

    NSData *uri = [[request.URL absoluteString] dataUsingEncoding:NSUTF8StringEncoding];
    NSDictionary *headers = request.allHTTPHeaderFields;
    uint32_t sizes[] = {OSSwapHostToBigInt32([uri length]), OSSwapHostToBigInt32([headers count])};
    NSMutableData *data = [NSMutableData dataWithBytes:sizes length:sizeof(sizes)];
    [data appendData:uri];
    for (NSString *name in headers) {
        NSData *key = [name dataUsingEncoding:NSUTF8StringEncoding];
        NSData *value = [[headers objectForKey:name] dataUsingEncoding:NSUTF8StringEncoding];
        uint32_t pair[] = {OSSwapHostToBigInt32([key length]), OSSwapHostToBigInt32([value length])};
        [data appendBytes:pair length:sizeof(pair)];
        [data appendData:key];
        [data appendData:value];
    }
    *opcode = DW_LOAD_REQUEST;
    return data;
}

static void nativeSocketCallback(CFSocketRef socket, CFSocketCallBackType type,
    CFDataRef address, const void *data, void *info) {
    _WKNativeBridge *bridge = [(id)info retain];
    [bridge socketReady:type];
    [bridge release];
}

@implementation _WKNativeBridge

- (instancetype)initWithOwner:(id <_WKNativeBridgeOwner>)owner {
    if (!(self = [super init]))
        return nil;

    int fd = WKNativeConnect();
    if (fd < 0) {
        [self release];
        return nil;
    }

    _owner = owner;
    _input = [[NSMutableData alloc] init];
    _output = [[NSMutableData alloc] init];
    CFSocketContext context = {0, self, NULL, NULL, NULL};
    _socket = CFSocketCreateWithNative(NULL, fd,
        kCFSocketReadCallBack | kCFSocketWriteCallBack, nativeSocketCallback, &context);
    if (!_socket) {
        close(fd);
        [self release];
        return nil;
    }

    CFSocketSetSocketFlags(_socket, kCFSocketCloseOnInvalidate | kCFSocketAutomaticallyReenableReadCallBack);
    _source = CFSocketCreateRunLoopSource(NULL, _socket, 0);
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
    id <_WKNativeBridgeOwner> owner = [_owner retain];
    [self invalidate];
    [owner _nativeUnavailable];
    [owner release];
}

- (void)send:(uint32_t)opcode identifier:(uint32_t)identifier data:(NSData *)data {
    if (!_socket)
        return;

    NSUInteger length = [data length];
    if (length > DW_MAX_PAYLOAD || [_output length] + length + 12 > DW_MAX_PAYLOAD) {
        [self fail];
        return;
    }

    uint32_t header[] = {OSSwapHostToBigInt32(length), OSSwapHostToBigInt32(opcode),
        OSSwapHostToBigInt32(identifier)};
    [_output appendBytes:header length:sizeof(header)];
    [_output appendData:data];
    CFSocketEnableCallBacks(_socket, kCFSocketWriteCallBack);
}

- (void)socketReady:(CFSocketCallBackType)type {
    WKNativeLogMethod(self, _cmd);
    id <_WKNativeBridgeOwner> owner = [_owner retain];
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
            else if (count == 0 || (errno != EAGAIN && errno != EWOULDBLOCK && errno != EINTR))
                [self fail];
        }
        if (_socket && [_output length])
            CFSocketEnableCallBacks(_socket, kCFSocketWriteCallBack);
    } else if (type == kCFSocketReadCallBack) {
        uint8_t buffer[8192];
        for (int batch = 0; batch < 8 && _socket; ++batch) {
            ssize_t count = recv(fd, buffer, sizeof(buffer), 0);
            if (count > 0) {
                [_input appendBytes:buffer length:count];
            } else {
                if (count == 0 || (errno != EAGAIN && errno != EWOULDBLOCK && errno != EINTR))
                    [self fail];
                break;
            }

            while (_socket && [_input length] >= 12) {
                const uint8_t *bytes = [_input bytes];
                uint32_t length = WKNativeReadU32(bytes);
                if (length > DW_MAX_PAYLOAD) {
                    [self fail];
                    break;
                }
                if ([_input length] < length + 12)
                    break;

                uint32_t opcode = WKNativeReadU32(bytes + 4), identifier = WKNativeReadU32(bytes + 8);
                NSData *payload = [NSData dataWithBytes:bytes + 12 length:length];
                [_input replaceBytesInRange:NSMakeRange(0, length + 12) withBytes:NULL length:0];
                [owner _nativeFrame:opcode identifier:identifier data:payload];
            }
        }
    }
    [owner release];
}

@end

__attribute__((visibility("hidden")))
@interface WKNativeWebViewBackend : NSObject <WKWebViewBackend, _WKNativeBridgeOwner> {
    // The web view is the client and owns the backend, which invalidates before it goes away.
    WKWebView <WKWebViewBackendClient> *_client;
    WKWebViewConfiguration *_configuration;
    _WKNativeBridge *_bridge;
    CGSubWindow *_subwindow;
    NSWindow *_window; // The window the subwindow is attached to.
    // A subwindow that cannot host another process's surface (Wayland): the helper shows the page in a
    // window of its own, transient for the subwindow's toplevel and shown while that toplevel is.
    BOOL _ownWindow, _parentMapped, _sentVisible, _sentContentVisible;
    NSString *_parentHandle, *_sentHandle;

    NSData *_pendingLoad;
    uint32_t _pendingOpcode;

    WKNavigation *_navigation;
    uint32_t _serial; // Identifies the client's navigation to the helper; 0 is the page's own.
    BOOL _committed, _ended; // Ended means finished or failed; nothing more is reported for it.
    NSURL *_URL; // The page URL the helper last reported.
}
@end

@implementation WKNativeWebViewBackend

+ (void)load {
    if (getenv("DARLING_WEBVIEW_SOCKET"))
        [WKWebView _setBackendClass:self];
}

- (instancetype)initWithClient:(id <WKWebViewBackendClient>)client configuration:(WKWebViewConfiguration *)configuration {
    if ((self = [super init])) {
        _client = (WKWebView <WKWebViewBackendClient> *)client;
        _configuration = [configuration retain];
    }
    return self;
}

- (void)_releaseSubwindow {
    if (_ownWindow)
        [_subwindow setToplevelHandler:nil];
    [_subwindow release];
    _subwindow = nil;
    _ownWindow = _parentMapped = NO;
    [_parentHandle release];
    _parentHandle = nil;
}

- (void)_teardown {
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    [_bridge invalidate];
    [_bridge release];
    _bridge = nil;
    [self _releaseSubwindow];
    [_pendingLoad release];
    _pendingLoad = nil;
}

- (void)invalidate {
    [self _teardown];
    _client = nil;
}

- (void)dealloc {
    [self _teardown];
    [_navigation release];
    [_URL release];
    [_sentHandle release];
    [_configuration release];
    [super dealloc];
}

#pragma mark - Navigations

// Returns the replaced navigation if it had not ended. The caller abandons it once the new one has
// started, so that the view keeps loading: the helper reports nothing more for it.
- (WKNavigation *)_setNavigation:(WKNavigation *)navigation {
    WKNavigation *previous = [_navigation autorelease];
    BOOL ended = _ended;
    _navigation = [navigation retain];
    _committed = NO;
    _ended = NO;
    return ended ? nil : previous;
}

- (void)_failNavigationWithError:(NSError *)error {
    if (!_navigation || _ended)
        return;
    _ended = YES;

    WKNavigation *navigation = [[_navigation retain] autorelease];
    if (_committed)
        [_client backendDidFailNavigation:navigation error:error];
    else
        [_client backendDidFailProvisionalNavigation:navigation error:error];
}

- (void)_failUnsupported {
    [self _failNavigationWithError:[NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorCannotConnectToHost userInfo:nil]];
}

- (void)startNavigation:(WKNavigation *)navigation {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(_failUnsupported) object:nil];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(_nativeUnavailable) object:nil];
    if (!++_serial)
        ++_serial;
    WKNavigation *replaced = [self _setNavigation:navigation];
    if (replaced)
        [_client backendDidAbandonNavigation:replaced];

    uint32_t opcode = 0;
    NSData *load = nativeLoad(navigation, &opcode);
    [_pendingLoad release];
    _pendingLoad = [load copy];
    _pendingOpcode = opcode;
    if (!load) {
        [self performSelector:@selector(_failUnsupported) withObject:nil afterDelay:0 inModes:@[NSRunLoopCommonModes]];
        return;
    }
    [self _updateNativeView];
}

// The helper has no stop request; the stopped navigation's further events are ignored.
- (void)stopLoading {
    [_pendingLoad release];
    _pendingLoad = nil;
    if (!++_serial)
        ++_serial;
    [_navigation release];
    _navigation = nil;
    _ended = NO;
}

// The helper has no history, reload or script requests.
- (WKNavigation *)goBack {
    return nil;
}

- (WKNavigation *)goForward {
    return nil;
}

- (WKNavigation *)reload {
    return nil;
}

- (void)evaluateJavaScript:(NSString *)script completionHandler:(void (^)(id, NSError *))completionHandler {
    if (!completionHandler)
        return;
    void (^handler)(id, NSError *) = [[completionHandler copy] autorelease];
    dispatch_async(dispatch_get_main_queue(), ^{
        handler(nil, [NSError errorWithDomain:WKErrorDomain code:WKErrorWebContentProcessTerminated
            userInfo:@{NSLocalizedDescriptionKey: @"The native web view helper cannot run scripts."}]);
    });
}

#pragma mark - Native view

- (BOOL)_connectWithParent:(uint32_t)parent size:(NSSize)size {
    _WKNativeWebsiteDataStoreBackend *store = (_WKNativeWebsiteDataStoreBackend *)_configuration.websiteDataStore._backend;
    if (![store isKindOfClass:[_WKNativeWebsiteDataStoreBackend class]] || ![store ensureLease])
        return NO;

    NSString *name = _configuration.applicationNameForUserAgent;
    NSData *applicationName = name ? [name dataUsingEncoding:NSUTF8StringEncoding] : [NSData data];
    if (!applicationName || applicationName.length > 16384)
        return NO;

    _bridge = [[_WKNativeBridge alloc] initWithOwner:self];
    if (!_bridge)
        return NO;

    uint64_t identifier = [store identifier];
    uint32_t parameters[] = {OSSwapHostToBigInt32(DW_VERSION), OSSwapHostToBigInt32(parent),
        OSSwapHostToBigInt32(MAX(1, MIN(16384, size.width))),
        OSSwapHostToBigInt32(MAX(1, MIN(16384, size.height))), OSSwapHostToBigInt32([store isPersistent]),
        OSSwapHostToBigInt32(identifier >> 32), OSSwapHostToBigInt32(identifier)};
    [_bridge send:DW_CREATE identifier:0 data:[NSData dataWithBytes:parameters length:sizeof(parameters)]];
    [_bridge send:DW_APPLICATION_NAME identifier:0 data:applicationName];
    [_sentHandle release];
    _sentHandle = nil;
    _sentVisible = NO;
    _sentContentVisible = YES;

    uint32_t diagnostics = OSSwapHostToBigInt32(128 |
        (getenv("DARLING_WEBVIEW_DIAGNOSTICS") ? 1 : 0) |
        (getenv("DARLING_WEBVIEW_SELECTOR_LOG") ? 2 : 0));
    [_bridge send:DW_CLIENT_EVENT identifier:0 data:[NSData dataWithBytes:&diagnostics length:4]];
    return YES;
}

- (void)_updateNativeView {
    WKWebView *view = _client;
    NSWindow *window = [view window];
    if (!view || (!_pendingLoad && !_bridge))
        return;

    NSRect rect = window ? [view convertRect:[view bounds] toView:nil] : [view bounds];
    if (!window && !_subwindow) {
        _subwindow = createParkedSubwindow(rect);
        if (!_subwindow)
            return; // Without parking, loading waits until the view is in a window.
    }
    if (window) {
        if (!_subwindow) {
            // Realize the native surface without ordering the window.
            (void)[window windowNumber];
            _subwindow = [[window _createSubWindowWithFrame:rect] retain];
            if ([_subwindow respondsToSelector:@selector(setToplevelHandler:)]) {
                _ownWindow = YES;
                __block WKNativeWebViewBackend *backend = self; // not retained: the backend clears the handler
                [_subwindow setToplevelHandler:^(NSString *handle, BOOL mapped) {
                    [backend _parentToplevelChanged:handle mapped:mapped];
                }];
            }
        } else {
            [_subwindow setFrame:rect];
        }
        if ([view isHiddenOrHasHiddenAncestor])
            [_subwindow hide];
        else
            [_subwindow show];
    }

    if (!_bridge && _pendingLoad)
        [self _connectWithParent:_ownWindow ? 0 : (uint32_t)(uintptr_t)[_subwindow nativeWindow]
            size:[view bounds].size];

    if (_bridge) {
        uint32_t size[] = {OSSwapHostToBigInt32(MAX(1, MIN(16384, rect.size.width))),
            OSSwapHostToBigInt32(MAX(1, MIN(16384, rect.size.height)))};
        [_bridge send:DW_RESIZE identifier:0 data:[NSData dataWithBytes:size length:sizeof(size)]];
        [self _updateOwnWindow];
        if (_pendingLoad) {
            [_bridge send:_pendingOpcode identifier:_serial data:_pendingLoad];
            [_pendingLoad release];
            _pendingLoad = nil;
        }
    } else if (_pendingLoad) {
        [self performSelector:@selector(_nativeUnavailable) withObject:nil afterDelay:0
            inModes:@[NSRunLoopCommonModes]];
    }
}

- (void)_parentToplevelChanged:(NSString *)handle mapped:(BOOL)mapped {
    [_parentHandle release];
    _parentHandle = [handle copy];
    _parentMapped = mapped;
    [self _updateOwnWindow];
}

- (void)_updateOwnWindow {
    if (!_bridge || !_ownWindow)
        return;

    NSString *handle = _parentMapped ? _parentHandle : nil;
    if (handle != _sentHandle && ![handle isEqualToString:_sentHandle]) {
        NSData *bytes = handle ? [handle dataUsingEncoding:NSUTF8StringEncoding] : [NSData data];
        if ([bytes length] <= DW_MAX_HANDLE) {
            [_bridge send:DW_TRANSIENT_FOR identifier:0 data:bytes];
            [_sentHandle release];
            _sentHandle = [handle copy];
        }
    }

    /* hiding the view, as apps do while a page loads, only hides the page;
     * the window follows the client's window, so it is not unmapped and mapped again. */
    BOOL visible = _parentMapped && [_client window];
    if (visible != _sentVisible) {
        uint32_t value = OSSwapHostToBigInt32(visible);
        [_bridge send:DW_VISIBLE identifier:0 data:[NSData dataWithBytes:&value length:4]];
        _sentVisible = visible;
    }

    BOOL contentVisible = ![_client isHiddenOrHasHiddenAncestor];
    if (contentVisible != _sentContentVisible) {
        uint32_t value = OSSwapHostToBigInt32(contentVisible);
        [_bridge send:DW_CONTENT_VISIBLE identifier:0 data:[NSData dataWithBytes:&value length:4]];
        _sentContentVisible = contentVisible;
    }
}

- (void)webView:(WKWebView *)webView willMoveToWindow:(NSWindow *)window {
    if (window != [webView window] && [_subwindow respondsToSelector:@selector(moveToWindow:frame:)] &&
            [_subwindow moveToWindow:nil frame:NSZeroRect])
        _window = nil;
}

- (void)webViewDidMoveToWindow:(WKWebView *)webView {
    NSWindow *window = [webView window];
    if (_window != window) {
        (void)[window windowNumber];
        BOOL moved = window && [_subwindow respondsToSelector:@selector(moveToWindow:frame:)] &&
            [_subwindow moveToWindow:[window platformWindow] frame:[webView convertRect:[webView bounds] toView:nil]];
        if (!moved) {
            [_bridge invalidate];
            [_bridge release];
            _bridge = nil;
            [self _releaseSubwindow];
        }
        _window = window;
    }
    [self _updateNativeView];
}

- (void)webViewDidChangeGeometry:(WKWebView *)webView {
    [self _updateNativeView];
}

#pragma mark - Helper events

- (void)_nativeUnavailable {
    [self _teardown];
    [self _failNavigationWithError:[NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorCannotConnectToHost userInfo:nil]];
}

// Sends the first decision back to the helper, from whichever thread decides.
static void (^nativeDecision(_WKNativeBridge *bridge, uint32_t identifier))(NSInteger) {
    __block BOOL decided = NO;
    return [[^(NSInteger policy) {
        @synchronized (bridge) {
            if (decided)
                return;
            decided = YES;
        }
        CFRunLoopPerformBlock(CFRunLoopGetMain(), kCFRunLoopCommonModes, ^{
            uint32_t decision = OSSwapHostToBigInt32((uint32_t)policy);
            [bridge send:DW_DECIDE identifier:identifier data:[NSData dataWithBytes:&decision length:4]];
        });
        CFRunLoopWakeUp(CFRunLoopGetMain());
    } copy] autorelease];
}

- (void)_protocolError {
    [_bridge invalidate];
    [self _nativeUnavailable];
}

- (void)_nativeFrame:(uint32_t)opcode identifier:(uint32_t)identifier data:(NSData *)data {
    WKNativeLogMethod(self, _cmd);
    id <WKNavigationDelegate> delegate = [_client navigationDelegate];
    if (getenv("DARLING_WEBVIEW_DIAGNOSTICS")) {
        uint32_t event = opcode == DW_LOAD_CHANGED && [data length] == 4 ?
            16 + WKNativeReadU32([data bytes]) : opcode == DW_POLICY ? 2 : 1;
        if ([delegate respondsToSelector:@selector(webView:didFinishNavigation:)])
            event |= 32;
        if (delegate)
            event |= 64;
        event = OSSwapHostToBigInt32(event);
        [_bridge send:DW_CLIENT_EVENT identifier:0 data:[NSData dataWithBytes:&event length:4]];
    }

    if (opcode == DW_READY)
        return;

    if (opcode == DW_URI_CHANGED) {
        if (identifier && identifier != _serial)
            return;
        NSString *string = [[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] autorelease];
        NSURL *url = [data length] && string ? [NSURL URLWithString:string] : nil;
        if ([data length] && !url) {
            [self _protocolError];
            return;
        }
        [_URL release];
        _URL = [url copy];
        [_client backendDidChangeURL:url];
        return;
    }

    if (opcode == DW_LOAD_PROGRESS && [data length] == 4) {
        uint32_t progress = WKNativeReadU32([data bytes]);
        if (progress <= 1000000 && (!identifier || identifier == _serial))
            [_client backendDidChangeEstimatedProgress:progress / 1000000.0];
        return;
    }

    if (opcode == DW_RESPONSE_POLICY) {
        WKNavigationResponse *response = nativeResponse(data);
        if (!response) {
            [self _protocolError];
            return;
        }
        [_client backendDecidePolicyForNavigationResponse:response
            decisionHandler:(void (^)(WKNavigationResponsePolicy))nativeDecision(_bridge, identifier)];
        return;
    }

    if (opcode == DW_POLICY) {
        WKNavigationAction *action = nativeAction(data);
        if (!action) {
            [self _protocolError];
            return;
        }
        [_client backendDecidePolicyForNavigationAction:action
            decisionHandler:(void (^)(WKNavigationActionPolicy))nativeDecision(_bridge, identifier)];
        return;
    }

    if (!((opcode == DW_LOAD_CHANGED && [data length] == 4) || (opcode == DW_LOAD_FAILED && [data length] == 8))) {
        [self _protocolError];
        return;
    }

    const uint8_t *bytes = [data bytes];
    uint32_t value = WKNativeReadU32(bytes + (opcode == DW_LOAD_FAILED ? 4 : 0));
    if (!identifier && opcode == DW_LOAD_CHANGED && value == 0) {
        // The page started a navigation of its own.
        NSURLRequest *request = _URL ? [NSURLRequest requestWithURL:_URL] : [[[NSURLRequest alloc] init] autorelease];
        WKNavigation *navigation = [[[WKNavigation alloc] initWithRequest:request] autorelease];
        WKNavigation *replaced = [[self _setNavigation:navigation] retain];
        [_client backendDidBeginNavigation:navigation];
        [_client backendDidStartProvisionalNavigation:navigation];
        if (replaced)
            [_client backendDidAbandonNavigation:replaced];
        [replaced release];
        return;
    }
    if ((identifier && identifier != _serial) || !_navigation)
        return;

    WKNavigation *navigation = [[_navigation retain] autorelease];
    if (opcode == DW_LOAD_FAILED) {
        uint32_t kind = WKNativeReadU32(bytes);
        NSError *error = kind == DW_ERROR_CANCELLED ?
            [NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorCancelled userInfo:nil] :
            [NSError errorWithDomain:@"DarlingWebKitErrorDomain" code:(int32_t)value
                userInfo:@{@"nativeErrorKind": @(kind)}];
        [self _failNavigationWithError:error];
    } else if (value == 0) {
        [_client backendDidStartProvisionalNavigation:navigation];
    } else if (value == 1) {
        [_client backendDidReceiveServerRedirectForProvisionalNavigation:navigation];
    } else if (value == 2) {
        _committed = YES;
        [_client backendDidCommitNavigation:navigation URL:_URL ?: navigation.request.URL];
    } else if (value == 3 && !_ended) {
        _ended = YES;
        if ([delegate respondsToSelector:@selector(webView:didFinishNavigation:)])
            WKNativeLogMethod(delegate, @selector(webView:didFinishNavigation:));
        [_client backendDidFinishNavigation:navigation];
    }
}

@end

#endif
