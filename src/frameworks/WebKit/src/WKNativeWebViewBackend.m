/*
 a WKWebView backend that renders through the native web view helper
 named by DARLING_WEBVIEW_SOCKET. On X11 the helper draws into a child window of the view's
 window; on Wayland, which cannot embed another client's surface, it renders offscreen and the
 view draws the frames it sends and forwards its input.
 Built with manual reference counting.
*/

#import <WebKit/WKWebView.h>
#import <WebKit/WKNavigationAction.h>
#import <WebKit/WKNavigationResponse.h>
#import <AppKit/NSWindow.h>
#import <AppKit/NSCursor.h>
#import <AppKit/NSGraphicsContext.h>
#import <AppKit/NSTrackingArea.h>
#import "WKWebViewBackend.h"
#import "WKNativeTransport.h"
#import "WKNativeDiagnostics.h"
#include <ctype.h>
#include "../../../native/webview/protocol.h"
#include <errno.h>
#include <limits.h>

#if __LP64__

// Wayland subwindows report their toplevel, the parent of the helper's portal dialogs (WaylandSubWindow.h).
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

// WebKitGTK reports some URIs with characters NSURL refuses, such as raw
// spaces, '|' or non-ASCII. Escapes them the way WebKit converts its URLs to NSURL.
static NSURL *nativeURL(const uint8_t *bytes, NSUInteger length) {
    NSString *string = [[[NSString alloc] initWithBytes:bytes length:length encoding:NSUTF8StringEncoding] autorelease];
    NSURL *url = string ? [NSURL URLWithString:string] : nil;
    if (url || !string)
        return url;

    NSMutableString *escaped = [NSMutableString stringWithCapacity:length * 3];
    BOOL fragment = NO;
    for (NSUInteger i = 0; i < length; ++i) {
        unsigned char value = bytes[i];
        BOOL hex = i + 2 < length && isxdigit(bytes[i + 1]) && isxdigit(bytes[i + 2]);
        BOOL keep = (value && value < 0x80 && (isalnum(value) || strchr("-._~:/?[]@!$&'()*+,;=", value))) ||
            (value == '%' && hex) || (value == '#' && !fragment);
        fragment |= value == '#';
        if (keep)
            [escaped appendFormat:@"%c", value];
        else
            [escaped appendFormat:@"%%%02X", value];
    }
    return [NSURL URLWithString:escaped];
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

    NSURL *url = nativeURL(bytes + 12, uriLength);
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

    NSURL *url = nativeURL(bytes + offset, uriLength);
    offset += uriLength;
    NSString *mime = [[[NSString alloc] initWithBytes:bytes + offset length:mimeLength encoding:NSUTF8StringEncoding] autorelease];
    offset += mimeLength;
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
        // Frames of an offscreen view run to megabytes; a callback reads up to 4 MB.
        uint8_t buffer[65536];
        for (int batch = 0; batch < 64 && _socket; ++batch) {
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
    // A subwindow that cannot host another process's surface (Wayland): it stays hidden, and the
    // helper renders offscreen into the canvas that the view draws.
    BOOL _offscreen, _parentMapped;
    NSString *_parentHandle, *_sentHandle;
    BOOL _firstResponder, _sentFocus, _hovering;
    uint32_t _sentWidth, _sentHeight;
    BOOL _drawsBackground;
    CGContextRef _canvas;
    void *_pixels;
    NSTrackingArea *_trackingArea;
    NSCursor *_cursor;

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
        _cursor = [[NSCursor arrowCursor] retain];
        _drawsBackground = YES;
        NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
        [center addObserver:self selector:@selector(_keyWindowChanged:) name:NSWindowDidBecomeKeyNotification object:nil];
        [center addObserver:self selector:@selector(_keyWindowChanged:) name:NSWindowDidResignKeyNotification object:nil];
    }
    return self;
}

- (void)_releaseCanvas {
    CGContextRelease(_canvas);
    _canvas = NULL;
    free(_pixels);
    _pixels = NULL;
}

// Drops the window-bound part of an offscreen view; the helper keeps rendering into the canvas.
- (void)_detachSubwindow {
    if (_offscreen)
        [_subwindow setToplevelHandler:nil];
    [_subwindow release];
    _subwindow = nil;
    _parentMapped = NO;
    [_parentHandle release];
    _parentHandle = nil;
    if (_trackingArea) {
        [_client removeTrackingArea:_trackingArea];
        [_trackingArea release];
        _trackingArea = nil;
    }
    _hovering = NO;
}

- (void)_releaseSubwindow {
    [self _detachSubwindow];
    _offscreen = NO;
    [self _releaseCanvas];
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
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [self _teardown];
    _client = nil;
}

- (void)dealloc {
    [self _teardown];
    [_navigation release];
    [_URL release];
    [_sentHandle release];
    [_cursor release];
    [_configuration release];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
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

// The helper has no history, reload, script or find requests.
- (WKNavigation *)goBack {
    return nil;
}

- (WKNavigation *)goForward {
    return nil;
}

- (WKNavigation *)reload {
    return nil;
}

- (void)_failScript:(void (^)(id, NSError *))completionHandler {
    if (!completionHandler)
        return;
    void (^handler)(id, NSError *) = [[completionHandler copy] autorelease];
    dispatch_async(dispatch_get_main_queue(), ^{
        handler(nil, [NSError errorWithDomain:WKErrorDomain code:WKErrorWebContentProcessTerminated
            userInfo:@{NSLocalizedDescriptionKey: @"The native web view helper cannot run scripts."}]);
    });
}

- (void)evaluateJavaScript:(NSString *)script inFrame:(WKFrameInfo *)frame inContentWorld:(WKContentWorld *)contentWorld completionHandler:(void (^)(id, NSError *))completionHandler {
    [self _failScript:completionHandler];
}

- (void)callAsyncJavaScript:(NSString *)functionBody arguments:(NSDictionary<NSString *, id> *)arguments inFrame:(WKFrameInfo *)frame inContentWorld:(WKContentWorld *)contentWorld completionHandler:(void (^)(id, NSError *))completionHandler {
    [self _failScript:completionHandler];
}

- (void)findString:(NSString *)string withConfiguration:(WKFindConfiguration *)configuration completionHandler:(void (^)(WKFindResult *))completionHandler {
    if (!completionHandler)
        return;
    void (^handler)(WKFindResult *) = [[completionHandler copy] autorelease];
    dispatch_async(dispatch_get_main_queue(), ^{
        handler([[[WKFindResult alloc] _initWithMatchFound:NO] autorelease]);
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
    if (!_drawsBackground)
        [self _sendDrawsBackground];
    [_sentHandle release];
    _sentHandle = nil;
    _sentFocus = NO;
    _sentWidth = _sentHeight = 0;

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
    if (!window && !_subwindow && !_offscreen) {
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
                _offscreen = YES;
                [_subwindow hide];
                __block WKNativeWebViewBackend *backend = self; // not retained: the backend clears the handler
                [_subwindow setToplevelHandler:^(NSString *handle, BOOL mapped) {
                    [backend _parentToplevelChanged:handle mapped:mapped];
                }];
                _trackingArea = [[NSTrackingArea alloc] initWithRect:NSZeroRect
                    options:NSTrackingMouseEnteredAndExited | NSTrackingMouseMoved | NSTrackingCursorUpdate |
                        NSTrackingActiveInActiveApp | NSTrackingInVisibleRect
                    owner:view userInfo:nil];
                [view addTrackingArea:_trackingArea];
            }
        } else {
            [_subwindow setFrame:rect];
        }
        if (_offscreen || [view isHiddenOrHasHiddenAncestor])
            [_subwindow hide];
        else
            [_subwindow show];
    }

    if (!_bridge && _pendingLoad)
        [self _connectWithParent:_offscreen ? 0 : (uint32_t)(uintptr_t)[_subwindow nativeWindow]
            size:[view bounds].size];

    if (_bridge) {
        // Applications may set an unchanged frame on every layout pass; only a new size reaches the page.
        uint32_t width = MAX(1, MIN(16384, rect.size.width)), height = MAX(1, MIN(16384, rect.size.height));
        if (width != _sentWidth || height != _sentHeight) {
            uint32_t size[] = {OSSwapHostToBigInt32(width), OSSwapHostToBigInt32(height)};
            [_bridge send:DW_RESIZE identifier:0 data:[NSData dataWithBytes:size length:sizeof(size)]];
            _sentWidth = width;
            _sentHeight = height;
        }
        [self _updateTransientParent];
        [self _updateFocus];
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
    [self _updateTransientParent];
}

- (void)_updateTransientParent {
    if (!_bridge || !_offscreen)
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
        if (!moved && _offscreen) {
            // Wayland subwindows cannot move, but an offscreen page needs none.
            [self _detachSubwindow];
        } else if (!moved) {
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

#pragma mark - Offscreen view

- (void)_send:(uint32_t)opcode values:(const uint32_t *)values count:(NSUInteger)count {
    uint32_t wire[3];
    for (NSUInteger i = 0; i < count; ++i)
        wire[i] = OSSwapHostToBigInt32(values[i]);
    [_bridge send:opcode identifier:0 data:[NSData dataWithBytes:wire length:count * 4]];
}

- (void)_sendDrawsBackground {
    uint32_t value = _drawsBackground;
    [self _send:DW_DRAWS_BACKGROUND values:&value count:1];
}

- (void)webView:(WKWebView *)webView setDrawsBackground:(BOOL)drawsBackground {
    if (_drawsBackground == drawsBackground)
        return;
    _drawsBackground = drawsBackground;
    if (_bridge)
        [self _sendDrawsBackground];
}

// The page has focus while the view is the first responder of the key window.
- (void)_updateFocus {
    BOOL focused = _offscreen && _firstResponder && [[_client window] isKeyWindow];
    if (!_bridge || !_offscreen || focused == _sentFocus)
        return;
    uint32_t value = focused;
    [self _send:DW_FOCUS values:&value count:1];
    _sentFocus = focused;
}

- (void)_keyWindowChanged:(NSNotification *)notification {
    if ([notification object] == [_client window])
        [self _updateFocus];
}

- (void)webView:(WKWebView *)webView didChangeFirstResponder:(BOOL)firstResponder {
    _firstResponder = firstResponder;
    [self _updateFocus];
}

static int32_t thousandths(CGFloat value) {
    return (int32_t)MAX(-2000000000.0, MIN(2000000000.0, round(value * 1000)));
}

// The key whose state a flagsChanged event reports is down when its modifier flag is set.
static NSUInteger modifierFlag(unsigned short keyCode) {
    switch (keyCode) {
    case 0x38: case 0x3C: return NSShiftKeyMask;
    case 0x3B: case 0x3E: return NSControlKeyMask;
    case 0x3A: case 0x3D: return NSAlternateKeyMask;
    case 0x37: case 0x36: return NSCommandKeyMask;
    case 0x39: return NSAlphaShiftKeyMask;
    case 0x3F: return NSFunctionKeyMask;
    default: return 0;
    }
}

- (BOOL)webView:(WKWebView *)webView handleEvent:(NSEvent *)event {
    if (!_offscreen)
        return NO;
    if (!_bridge)
        return YES;

    NSEventType type = [event type];
    NSPoint point = [webView convertPoint:[event locationInWindow] fromView:nil];
    uint32_t values[3];
    switch (type) {
    case NSLeftMouseDown: case NSRightMouseDown: case NSOtherMouseDown:
    case NSLeftMouseUp: case NSRightMouseUp: case NSOtherMouseUp: {
        BOOL down = type == NSLeftMouseDown || type == NSRightMouseDown || type == NSOtherMouseDown;
        if (down && [[webView window] firstResponder] != webView)
            [[webView window] makeFirstResponder:webView];
        values[0] = (uint32_t)(int32_t)lround(point.x);
        values[1] = (uint32_t)(int32_t)lround(point.y);
        [self _send:DW_POINTER values:values count:2];
        values[0] = type == NSLeftMouseDown || type == NSLeftMouseUp ? 0 :
            type == NSRightMouseDown || type == NSRightMouseUp ? 1 : (uint32_t)[event buttonNumber];
        values[1] = down;
        [self _send:DW_BUTTON values:values count:2];
        return YES;
    }
    case NSMouseEntered:
        _hovering = YES;
        [_cursor set];
        // fall through
    case NSMouseMoved: case NSLeftMouseDragged: case NSRightMouseDragged: case NSOtherMouseDragged:
        values[0] = (uint32_t)(int32_t)lround(point.x);
        values[1] = (uint32_t)(int32_t)lround(point.y);
        [self _send:DW_POINTER values:values count:2];
        return YES;
    case NSMouseExited:
        _hovering = NO;
        [self _send:DW_POINTER_LEFT values:NULL count:0];
        return YES;
    case NSCursorUpdate:
        [_cursor set];
        return YES;
    case NSScrollWheel: {
        BOOL precise = [event hasPreciseScrollingDeltas];
        values[0] = precise;
        values[1] = (uint32_t)thousandths([event scrollingDeltaX]);
        values[2] = (uint32_t)thousandths([event scrollingDeltaY]);
        [self _send:DW_SCROLL values:values count:3];
        return YES;
    }
    case NSKeyDown: case NSKeyUp:
        // The helper repeats held keys itself.
        if (type == NSKeyDown && [event isARepeat])
            return YES;
        values[0] = [event keyCode];
        values[1] = type == NSKeyDown;
        [self _send:DW_KEY values:values count:2];
        return YES;
    case NSFlagsChanged: {
        NSUInteger flag = modifierFlag([event keyCode]);
        if (!flag)
            return YES;
        values[0] = [event keyCode];
        values[1] = ([event modifierFlags] & flag) != 0;
        if (flag == NSAlphaShiftKeyMask) {
            // Caps Lock reports its lock state; the page sees one press per change.
            values[1] = 1;
            [self _send:DW_KEY values:values count:2];
            values[1] = 0;
        }
        [self _send:DW_KEY values:values count:2];
        return YES;
    }
    default:
        return NO;
    }
}

- (void)webView:(WKWebView *)webView drawRect:(NSRect)rect {
    if (!_canvas)
        return;

    CGContextRef context = [[NSGraphicsContext currentContext] graphicsPort];
    CGImageRef image = CGBitmapContextCreateImage(_canvas);
    if (!context || !image) {
        CGImageRelease(image);
        return;
    }
    CGFloat width = CGBitmapContextGetWidth(_canvas), height = CGBitmapContextGetHeight(_canvas);
    CGContextSaveGState(context);
    // The view is flipped; the canvas rows run top-down.
    CGContextTranslateCTM(context, 0, height);
    CGContextScaleCTM(context, 1, -1);
    CGContextDrawImage(context, CGRectMake(0, 0, width, height), image);
    CGContextRestoreGState(context);
    CGImageRelease(image);
}

// Applies a DW_FRAME patch; NO when it is malformed.
- (BOOL)_applyFrame:(NSData *)data {
    if ([data length] < 24)
        return NO;

    const uint8_t *bytes = [data bytes];
    uint32_t width = WKNativeReadU32(bytes), height = WKNativeReadU32(bytes + 4);
    uint32_t x = WKNativeReadU32(bytes + 8), y = WKNativeReadU32(bytes + 12);
    uint32_t w = WKNativeReadU32(bytes + 16), h = WKNativeReadU32(bytes + 20);
    if (width > 16384 || height > 16384 || x > width || w > width - x || y > height || h > height - y ||
            [data length] - 24 != (NSUInteger)w * h * 4)
        return NO;

    if (!_canvas || CGBitmapContextGetWidth(_canvas) != width || CGBitmapContextGetHeight(_canvas) != height) {
        [self _releaseCanvas];
        if (!width || !height)
            return YES;
        _pixels = calloc((size_t)width * height, 4);
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        _canvas = _pixels ? CGBitmapContextCreate(_pixels, width, height, 8, (size_t)width * 4, space,
            kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little) : NULL;
        CGColorSpaceRelease(space);
        if (!_canvas) {
            [self _releaseCanvas];
            return YES;
        }
        [_client setNeedsDisplay:YES];
    }

    for (uint32_t row = 0; row < h; ++row)
        memcpy((uint8_t *)_pixels + ((size_t)(y + row) * width + x) * 4, bytes + 24 + (size_t)row * w * 4, (size_t)w * 4);
    [_client setNeedsDisplayInRect:NSMakeRect(x, y, w, h)];
    return YES;
}

- (void)_applyCursor:(uint32_t)shape {
    NSCursor *cursor;
    switch (shape) {
    case DW_CURSOR_POINTING_HAND: cursor = [NSCursor pointingHandCursor]; break;
    case DW_CURSOR_IBEAM: cursor = [NSCursor IBeamCursor]; break;
    case DW_CURSOR_CROSSHAIR: cursor = [NSCursor crosshairCursor]; break;
    case DW_CURSOR_NOT_ALLOWED: cursor = [NSCursor operationNotAllowedCursor]; break;
    case DW_CURSOR_OPEN_HAND: cursor = [NSCursor openHandCursor]; break;
    case DW_CURSOR_CLOSED_HAND: cursor = [NSCursor closedHandCursor]; break;
    case DW_CURSOR_RESIZE_LEFT_RIGHT: cursor = [NSCursor resizeLeftRightCursor]; break;
    case DW_CURSOR_RESIZE_UP_DOWN: cursor = [NSCursor resizeUpDownCursor]; break;
    // GUESS: a page that hides the pointer is rare enough to show the arrow instead.
    default: cursor = [NSCursor arrowCursor]; break;
    }
    [cursor retain];
    [_cursor release];
    _cursor = cursor;
    if (_hovering)
        [_cursor set];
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
    if (opcode == DW_FRAME || opcode == DW_CURSOR) {
        if (!_offscreen || (opcode == DW_FRAME ? ![self _applyFrame:data] : [data length] != 4))
            [self _protocolError];
        else if (opcode == DW_CURSOR)
            [self _applyCursor:WKNativeReadU32([data bytes])];
        return;
    }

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
        NSURL *url = [data length] ? nativeURL([data bytes], [data length]) : nil;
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
