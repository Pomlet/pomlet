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

#import <WebKit/WKWebView.h>

#import <WebKit/WKNavigationAction.h>
#import <WebKit/WKNavigationResponse.h>
#include <limits.h>
#include <string.h>
#import <AppKit/NSWindow.h>
#import <CoreFoundation/CoreFoundation.h>
#import <objc/runtime.h>
#include "../../../native/webview/protocol.h"
#include "WKNativeTransport.h"
#include <sys/socket.h>
#include <sys/un.h>
#include <fcntl.h>
#include <unistd.h>
#include <errno.h>
#include <stdlib.h>
#include <string.h>
#include <libkern/OSByteOrder.h>

@interface WKNavigationAction (NativeTransport)
- (instancetype)_initWithRequest:(NSURLRequest *)request type:(WKNavigationType)type;
@end

@interface WKNavigationResponse (NativeTransport)
- (instancetype)_initWithResponse:(NSURLResponse *)response mainFrame:(BOOL)mainFrame canShow:(BOOL)canShow;
@end

@interface WKWebView (NativeTransport)
- (void)_nativeFrame:(uint32_t)opcode identifier:(uint32_t)identifier data:(NSData *)data;
- (void)_nativeUnavailable;
- (void)_updateNativeView;
- (void)_setNativeLoading:(BOOL)loading;
- (void)_setNativeProgress:(double)progress;
- (void)_setNativeURL:(NSURL *)url;
@end

static uint32_t nativeReadU32(const void *data) {
    uint32_t value;
    memcpy(&value, data, sizeof(value));
    return OSSwapBigToHostInt32(value);
}

static id createParkedSubwindow(NSRect frame) {
    NSWindow *host = [[NSWindow alloc] initWithContentRect:frame
        styleMask:NSBorderlessWindowMask backing:NSBackingStoreBuffered defer:YES];
    // Realize a surface without ordering it or making it key.
    (void)[host windowNumber];
    id subwindow = [[host _createSubWindowWithFrame:frame] retain];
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
    uint32_t type = nativeReadU32(bytes);
    if (type > 4 && type != UINT32_MAX)
        return nil;
    uint32_t uriLength = nativeReadU32(bytes + 4), methodLength = nativeReadU32(bytes + 8);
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
    return [[[WKNavigationAction alloc] _initWithRequest:request
        type:(int32_t)type] autorelease];
}

static WKNavigationResponse *nativeResponse(NSData *data) {
    if ([data length] < 28)
        return nil;
    const uint8_t *bytes = [data bytes];
    NSUInteger available = [data length], offset = 28;
    uint32_t flags = nativeReadU32(bytes), status = nativeReadU32(bytes + 4);
    uint64_t length = ((uint64_t)nativeReadU32(bytes + 8) << 32) | nativeReadU32(bytes + 12);
    uint32_t uriLength = nativeReadU32(bytes + 16), mimeLength = nativeReadU32(bytes + 20);
    uint32_t count = nativeReadU32(bytes + 24);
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
        uint32_t nameLength = nativeReadU32(bytes + offset), valueLength = nativeReadU32(bytes + offset + 4);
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
    /* WebKitURIResponse exposes no HTTP version. Foundation needs a version
     * string to construct its public status/header metadata. */
    NSURLResponse *response = status ?
        [[[NSHTTPURLResponse alloc] initWithURL:url statusCode:status HTTPVersion:@"HTTP/1.1" headerFields:headers] autorelease] :
        [[[NSURLResponse alloc] initWithURL:url MIMEType:mime expectedContentLength:length <= LLONG_MAX ? (long long)length : -1 textEncodingName:nil] autorelease];
    return [[[WKNavigationResponse alloc] _initWithResponse:response mainFrame:(flags & 1) != 0 canShow:(flags & 2) != 0] autorelease];
}

static void nativeSocketCallback(CFSocketRef socket, CFSocketCallBackType type,
    CFDataRef address, const void *data, void *info) {
    _WKNativeBridge *bridge = [(id)info retain];
    [bridge socketReady:type];
    [bridge release];
}

@implementation _WKNativeBridge
- (instancetype)initWithOwner:(id)owner {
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

- (instancetype)initWithOwner:(id)owner parent:(uint32_t)parent size:(NSSize)size {
    if (!(self = [self initWithOwner:owner]))
        return nil;
    WKWebsiteDataStore *store = [(WKWebView *)owner configuration].websiteDataStore;
    if (![store _ensureNativeLease]) {
        [self release];
        return nil;
    }
    uint32_t parameters[] = {OSSwapHostToBigInt32(DW_VERSION), OSSwapHostToBigInt32(parent),
        OSSwapHostToBigInt32(MAX(1, MIN(16384, size.width))),
        OSSwapHostToBigInt32(MAX(1, MIN(16384, size.height))), OSSwapHostToBigInt32(store.isPersistent),
        OSSwapHostToBigInt32([store _nativeIdentifier] >> 32), OSSwapHostToBigInt32([store _nativeIdentifier])};
    [self send:DW_CREATE identifier:0 data:[NSData dataWithBytes:parameters length:sizeof(parameters)]];
    NSString *name = [(WKWebView *)owner configuration].applicationNameForUserAgent;
    NSData *applicationName = name ? [name dataUsingEncoding:NSUTF8StringEncoding] : [NSData data];
    if (!applicationName || applicationName.length > 16384) {
        [self release];
        return nil;
    }
    [self send:DW_APPLICATION_NAME identifier:0 data:applicationName];
    uint32_t diagnostics = OSSwapHostToBigInt32(128 |
        (getenv("DARLING_WEBVIEW_DIAGNOSTICS") ? 1 : 0) |
        (getenv("DARLING_WEBVIEW_SELECTOR_LOG") ? 2 : 0));
    [self send:DW_CLIENT_EVENT identifier:0 data:[NSData dataWithBytes:&diagnostics length:4]];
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
    id owner = [_owner retain];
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
    id owner = [_owner retain];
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
            if (count > 0)
                [_input appendBytes:buffer length:count];
            else {
                if (count == 0 || (errno != EAGAIN && errno != EWOULDBLOCK && errno != EINTR))
                    [self fail];
                break;
            }
            while (_socket && [_input length] >= 12) {
                const uint8_t *bytes = [_input bytes];
                uint32_t length = nativeReadU32(bytes);
                if (length > DW_MAX_PAYLOAD) {
                    [self fail];
                    break;
                }
                if ([_input length] < length + 12)
                    break;
                uint32_t opcode = nativeReadU32(bytes + 4), identifier = nativeReadU32(bytes + 8);
                NSData *payload = [NSData dataWithBytes:bytes + 12 length:length];
                [_input replaceBytesInRange:NSMakeRange(0, length + 12) withBytes:NULL length:0];
                [owner _nativeFrame:opcode identifier:identifier data:payload];
            }
        }
    }
    [owner release];
}
@end

@implementation WKWebView

- (instancetype)initWithFrame:(CGRect)frame {
    WKWebViewConfiguration *configuration = [[[WKWebViewConfiguration alloc] init] autorelease];
    return [self initWithFrame:frame configuration:configuration];
}

- (instancetype)initWithFrame:(CGRect)frame configuration:(WKWebViewConfiguration *)configuration {
    if ((self = [super initWithFrame:frame])) {
        if (configuration == nil) {
            [self release];
            [NSException raise:NSInvalidArgumentException format:@"configuration must not be nil"];
            return nil;
        }

        _configuration = [configuration copy];
    }
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) {
        WKWebViewConfiguration *configuration = [coder decodeObjectForKey:@"WKConfiguration"];
        _configuration = configuration ? [configuration copy] : [[WKWebViewConfiguration alloc] init];
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder {
    [super encodeWithCoder:coder];
    [coder encodeObject:_configuration forKey:@"WKConfiguration"];
}

- (WKWebViewConfiguration *)configuration {
    return _configuration;
}

- (void)dealloc {
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    [_nativeBridge invalidate];
    [_nativeBridge release];
    _nativeBridge = nil;
    [_nativeSubwindow release];
    _nativeSubwindow = nil;
    [_pendingLoad release];
    _pendingLoad = nil;
    [_navigation release];
    [_URL release];
    objc_storeWeak(&_navigationDelegate, nil);
    objc_storeWeak(&_UIDelegate, nil);
    [_configuration release];
    [super dealloc];
}

- (id<WKNavigationDelegate>)navigationDelegate {
    return objc_loadWeak(&_navigationDelegate);
}

- (id<WKUIDelegate>)UIDelegate {
    return objc_loadWeak(&_UIDelegate);
}

- (void)setUIDelegate:(id<WKUIDelegate>)delegate {
    objc_storeWeak(&_UIDelegate, delegate);
}

- (void)setNavigationDelegate:(id<WKNavigationDelegate>)delegate {
    WKNativeLogMethod(self, _cmd);
    WKNativeLogMethod(delegate, _cmd);
    if (getenv("DARLING_WEBVIEW_SELECTOR_LOG")) {
        for (Class type = [delegate class]; type && type != [NSObject class]; type = class_getSuperclass(type)) {
            unsigned count;
            Method *methods = class_copyMethodList(type, &count);
            for (unsigned i = 0; i < count; ++i) {
                SEL selector = method_getName(methods[i]);
                const char *name = sel_getName(selector);
                if (!strncmp(name, "webView:", 8) || !strncmp(name, "observeValueForKeyPath:", 22))
                    WKNativeLogMethod(delegate, selector);
            }
            free(methods);
        }
    }
    objc_storeWeak(&_navigationDelegate, delegate);
}

- (NSURL *)URL { return _URL; }

- (void)_setNativeURL:(NSURL *)url {
    if (_URL == url || [_URL isEqual:url])
        return;
    [self willChangeValueForKey:@"URL"];
    [_URL release];
    _URL = [url copy];
    [self didChangeValueForKey:@"URL"];
}

- (BOOL)respondsToSelector:(SEL)selector {
    BOOL available = [super respondsToSelector:selector];
    if (!available)
        WKNativeLogMethod(self, selector);
    return available;
}

+ (BOOL)instancesRespondToSelector:(SEL)selector {
    BOOL available = [super instancesRespondToSelector:selector];
    if (!available)
        WKNativeLogMethod(self, selector);
    return available;
}

- (BOOL)isLoading { return _loading; }
- (double)estimatedProgress { return _estimatedProgress; }

- (void)_setNativeLoading:(BOOL)loading {
    if (_loading == loading)
        return;
    [self willChangeValueForKey:@"loading"];
    _loading = loading;
    [self didChangeValueForKey:@"loading"];
}

- (void)_setNativeProgress:(double)progress {
    if (_estimatedProgress == progress)
        return;
    [self willChangeValueForKey:@"estimatedProgress"];
    _estimatedProgress = progress;
    [self didChangeValueForKey:@"estimatedProgress"];
}

- (void)addObserver:(NSObject *)observer forKeyPath:(NSString *)keyPath options:(NSKeyValueObservingOptions)options context:(void *)context {
    WKNativeLogMethod(self, _cmd);
    if ([keyPath isEqualToString:@"loading"])
        WKNativeLogMethod(self, NSSelectorFromString(@"observe_loading"));
    if ([keyPath isEqualToString:@"estimatedProgress"])
        WKNativeLogMethod(self, NSSelectorFromString(@"observe_estimatedProgress"));
    [super addObserver:observer forKeyPath:keyPath options:options context:context];
}

- (void)_nativeUnavailable {
    if (!_navigation || _navigationFailed)
        return;
    _navigationFailed = YES;
    [self _setNativeLoading:NO];
    [_nativeBridge invalidate];
    [_nativeBridge release];
    _nativeBridge = nil;
    [_nativeSubwindow release];
    _nativeSubwindow = nil;
    [_pendingLoad release];
    _pendingLoad = nil;
    WKNavigation *navigation = [[_navigation retain] autorelease];
    id<WKNavigationDelegate> delegate = [[self navigationDelegate] retain];
    NSError *error = [NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorCannotConnectToHost userInfo:nil];
    if (_navigationCommitted) {
        if ([delegate respondsToSelector:@selector(webView:didFailNavigation:withError:)])
            [delegate webView:self didFailNavigation:navigation withError:error];
    } else if ([delegate respondsToSelector:@selector(webView:didFailProvisionalNavigation:withError:)]) {
        [delegate webView:self didFailProvisionalNavigation:navigation withError:error];
    }
    [delegate release];
}

- (void)_updateNativeView {
    NSWindow *window = [self window];
    if (!_pendingLoad && !_nativeBridge)
        return;

    NSRect rect = window ? [self convertRect:[self bounds] toView:nil] : [self bounds];
    if (!window && !_nativeSubwindow) {
        _nativeSubwindow = createParkedSubwindow(rect);
        if (!_nativeSubwindow)
            return; // Backends without parking defer loading until attachment.
    }
    if (window) {
        if (!_nativeSubwindow) {
            /* Realize the native surface without ordering the NSWindow. */
            (void)[window windowNumber];
            _nativeSubwindow = [[window _createSubWindowWithFrame:rect] retain];
        } else
            [_nativeSubwindow setFrame:rect];
        if ([self isHiddenOrHasHiddenAncestor])
            [_nativeSubwindow hide];
        else
            [_nativeSubwindow show];
    }

    if (!_nativeBridge && _pendingLoad) {
        _nativeBridge = [[_WKNativeBridge alloc] initWithOwner:self
            parent:(uint32_t)(uintptr_t)[_nativeSubwindow nativeWindow] size:[self bounds].size];
    }
    if (_nativeBridge) {
        uint32_t size[] = {OSSwapHostToBigInt32(MAX(1, MIN(16384, rect.size.width))),
            OSSwapHostToBigInt32(MAX(1, MIN(16384, rect.size.height)))};
        [_nativeBridge send:DW_RESIZE identifier:0 data:[NSData dataWithBytes:size length:sizeof(size)]];
        if (_pendingLoad) {
            [_nativeBridge send:_pendingOpcode identifier:_navigationSerial data:_pendingLoad];
            [_pendingLoad release];
            _pendingLoad = nil;
        }
    } else if (_pendingLoad) {
        [self performSelector:@selector(_nativeUnavailable) withObject:nil afterDelay:0
            inModes:@[NSRunLoopCommonModes]];
    }
}

- (void)viewWillMoveToWindow:(NSWindow *)window {
    [super viewWillMoveToWindow:window];
    if (window != [self window] && [_nativeSubwindow respondsToSelector:@selector(moveToWindow:frame:)] &&
            [_nativeSubwindow moveToWindow:nil frame:NSZeroRect])
        _nativeWindow = nil;
}

- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    if (_nativeWindow != [self window]) {
        (void)[[self window] windowNumber];
        BOOL moved = [self window] && [_nativeSubwindow respondsToSelector:@selector(moveToWindow:frame:)] &&
            [_nativeSubwindow moveToWindow:[[self window] platformWindow]
                frame:[self convertRect:[self bounds] toView:nil]];
        if (!moved) {
            [_nativeBridge invalidate];
            [_nativeBridge release];
            _nativeBridge = nil;
            [_nativeSubwindow release];
            _nativeSubwindow = nil;
        }
        _nativeWindow = [self window];
    }
    [self _updateNativeView];
}

- (void)setFrameSize:(NSSize)size {
    [super setFrameSize:size];
    [self _updateNativeView];
}

- (void)setFrameOrigin:(NSPoint)origin {
    [super setFrameOrigin:origin];
    [self _updateNativeView];
}

- (void)setBounds:(NSRect)bounds {
    [super setBounds:bounds];
    [self _updateNativeView];
}

- (void)setHidden:(BOOL)hidden {
    WKNativeLogMethod(self, _cmd);
    [super setHidden:hidden];
}

- (void)viewDidHide {
    [super viewDidHide];
    [self _updateNativeView];
}

- (void)viewDidUnhide {
    [super viewDidUnhide];
    [self _updateNativeView];
}

- (WKNavigation *)_load:(NSData *)data opcode:(uint32_t)opcode URL:(NSURL *)url {
    if (![NSThread isMainThread])
        [NSException raise:NSInternalInconsistencyException format:@"WKWebView must be used on the main thread"];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(_nativeUnavailable) object:nil];
    [_pendingLoad release];
    _pendingLoad = [data copy];
    _pendingOpcode = opcode;
    [_navigation release];
    _navigation = [[WKNavigation alloc] init];
    if (!++_navigationSerial)
        ++_navigationSerial;
    _navigationCommitted = NO;
    _navigationFailed = NO;
    [self _setNativeURL:url];
    [self _setNativeProgress:0];
    [self _setNativeLoading:YES];
    [self _updateNativeView];
    return [[_navigation retain] autorelease];
}

- (WKNavigation *)loadRequest:(NSURLRequest *)request {
    WKNativeLogMethod(self, _cmd);
    if (!request || !request.URL)
        [NSException raise:NSInvalidArgumentException format:@"request must have a URL"];
    if ((request.HTTPMethod && ![request.HTTPMethod isEqualToString:@"GET"]) ||
        [request.HTTPBody length] || request.HTTPBodyStream) {
        WKNavigation *navigation = [self _load:nil opcode:0 URL:request.URL];
        [_nativeBridge invalidate];
        [self performSelector:@selector(_nativeUnavailable) withObject:nil afterDelay:0
            inModes:@[NSRunLoopCommonModes]];
        return navigation;
    }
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
    return [self _load:data opcode:DW_LOAD_REQUEST URL:request.URL];
}

- (WKNavigation *)loadHTMLString:(NSString *)string baseURL:(NSURL *)baseURL {
    WKNativeLogMethod(self, _cmd);
    if (!string)
        [NSException raise:NSInvalidArgumentException format:@"HTML must not be nil"];
    NSData *base = [[baseURL absoluteString] dataUsingEncoding:NSUTF8StringEncoding] ?: [NSData data];
    NSData *html = [string dataUsingEncoding:NSUTF8StringEncoding];
    uint32_t size = OSSwapHostToBigInt32([base length]);
    NSMutableData *data = [NSMutableData dataWithBytes:&size length:sizeof(size)];
    [data appendData:base];
    [data appendData:html];
    return [self _load:data opcode:DW_LOAD_HTML URL:baseURL];
}

- (void)_nativeFrame:(uint32_t)opcode identifier:(uint32_t)identifier data:(NSData *)data {
    WKNativeLogMethod(self, _cmd);
    if (getenv("DARLING_WEBVIEW_DIAGNOSTICS")) {
        uint32_t event = opcode == DW_LOAD_CHANGED && [data length] == 4 ?
            16 + nativeReadU32([data bytes]) : opcode == DW_POLICY ? 2 : 1;
        if ([[self navigationDelegate] respondsToSelector:@selector(webView:didFinishNavigation:)])
            event |= 32;
        if ([self navigationDelegate])
            event |= 64;
        event = OSSwapHostToBigInt32(event);
        [_nativeBridge send:DW_CLIENT_EVENT identifier:0 data:[NSData dataWithBytes:&event length:4]];
    }
    if (opcode == DW_READY)
        return;
    if (opcode == DW_URI_CHANGED) {
        if (identifier && identifier != _navigationSerial)
            return;
        NSString *string = [[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] autorelease];
        NSURL *url = [data length] && string ? [NSURL URLWithString:string] : nil;
        if ([data length] && !url) {
            [_nativeBridge invalidate];
            [self _nativeUnavailable];
        } else {
            [self _setNativeURL:url];
        }
        return;
    }
    if (opcode == DW_LOAD_PROGRESS && [data length] == 4) {
        uint32_t progress = nativeReadU32([data bytes]);
        if (progress <= 1000000 && (!identifier || identifier == _navigationSerial))
            [self _setNativeProgress:progress / 1000000.0];
        return;
    }
    id<WKNavigationDelegate> delegate = [[self navigationDelegate] retain];
    if (opcode == DW_RESPONSE_POLICY) {
        WKNavigationResponse *response = nativeResponse(data);
        if (!response) {
            [_nativeBridge invalidate];
            [self _nativeUnavailable];
        } else {
            _WKNativeBridge *bridge = [[_nativeBridge retain] autorelease];
            __block BOOL decided = NO;
            void (^reply)(WKNavigationResponsePolicy) = ^(WKNavigationResponsePolicy policy) {
                @synchronized(bridge) {
                    if (decided)
                        return;
                    decided = YES;
                }
                CFRunLoopPerformBlock(CFRunLoopGetMain(), kCFRunLoopCommonModes, ^{
                    uint32_t decision = OSSwapHostToBigInt32((uint32_t)policy);
                    [bridge send:DW_DECIDE identifier:identifier data:[NSData dataWithBytes:&decision length:4]];
                });
                CFRunLoopWakeUp(CFRunLoopGetMain());
            };
            if ([delegate respondsToSelector:@selector(webView:decidePolicyForNavigationResponse:decisionHandler:)])
                [delegate webView:self decidePolicyForNavigationResponse:response decisionHandler:reply];
            else
                reply(WKNavigationResponsePolicyAllow);
        }
    } else if (opcode == DW_POLICY) {
        WKNavigationAction *action = nativeAction(data);
        if (!action) {
            [_nativeBridge invalidate];
            [self _nativeUnavailable];
        } else {
            _WKNativeBridge *bridge = _nativeBridge;
            __block BOOL decided = NO;
            void (^reply)(WKNavigationActionPolicy) = ^(WKNavigationActionPolicy policy) {
                @synchronized(bridge) {
                    if (decided)
                        return;
                    decided = YES;
                }
                CFRunLoopPerformBlock(CFRunLoopGetMain(), kCFRunLoopCommonModes, ^{
                    uint32_t decision = OSSwapHostToBigInt32((uint32_t)policy);
                    [bridge send:DW_DECIDE identifier:identifier data:[NSData dataWithBytes:&decision length:4]];
                });
                CFRunLoopWakeUp(CFRunLoopGetMain());
            };
            if ([delegate respondsToSelector:@selector(webView:decidePolicyForNavigationAction:preferences:decisionHandler:)]) {
                [delegate webView:self decidePolicyForNavigationAction:action
                    preferences:_configuration.defaultWebpagePreferences
                    decisionHandler:^(WKNavigationActionPolicy policy, WKWebpagePreferences *preferences) { reply(policy); }];
            } else if ([delegate respondsToSelector:@selector(webView:decidePolicyForNavigationAction:decisionHandler:)]) {
                [delegate webView:self decidePolicyForNavigationAction:action decisionHandler:reply];
            } else {
                reply(WKNavigationActionPolicyAllow);
            }
        }
    } else if ((opcode == DW_LOAD_CHANGED && [data length] == 4) ||
        (opcode == DW_LOAD_FAILED && [data length] == 8)) {
        const uint8_t *bytes = [data bytes];
        uint32_t value = nativeReadU32(bytes + (opcode == DW_LOAD_FAILED ? 4 : 0));
        if (!identifier && opcode == DW_LOAD_CHANGED && value == 0) {
            [_navigation release];
            _navigation = [[WKNavigation alloc] init];
            _navigationCommitted = NO;
            _navigationFailed = NO;
        }
        if (identifier && identifier != _navigationSerial) {
            [delegate release];
            return;
        }
        WKNavigation *navigation = [[_navigation retain] autorelease];
        if (opcode == DW_LOAD_FAILED) {
            _navigationFailed = YES;
            [self _setNativeLoading:NO];
            uint32_t kind = nativeReadU32(bytes);
            NSError *error = kind == DW_ERROR_CANCELLED ?
                [NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorCancelled userInfo:nil] :
                [NSError errorWithDomain:@"DarlingWebKitErrorDomain" code:(int32_t)value
                    userInfo:@{@"nativeErrorKind": @(kind)}];
            if (_navigationCommitted) {
                if ([delegate respondsToSelector:@selector(webView:didFailNavigation:withError:)])
                    [delegate webView:self didFailNavigation:navigation withError:error];
            } else if ([delegate respondsToSelector:@selector(webView:didFailProvisionalNavigation:withError:)]) {
                [delegate webView:self didFailProvisionalNavigation:navigation withError:error];
            }
        } else if (value == 0) {
            [self _setNativeProgress:0];
            [self _setNativeLoading:YES];
            if ([delegate respondsToSelector:@selector(webView:didStartProvisionalNavigation:)])
                [delegate webView:self didStartProvisionalNavigation:navigation];
        } else if (value == 1) {
            if ([delegate respondsToSelector:@selector(webView:didReceiveServerRedirectForProvisionalNavigation:)])
                [delegate webView:self didReceiveServerRedirectForProvisionalNavigation:navigation];
        } else if (value == 2) {
            _navigationCommitted = YES;
            if ([delegate respondsToSelector:@selector(webView:didCommitNavigation:)])
                [delegate webView:self didCommitNavigation:navigation];
        } else if (value == 3 && !_navigationFailed) {
            [self _setNativeProgress:1];
            [self _setNativeLoading:NO];
            if ([delegate respondsToSelector:@selector(webView:didFinishNavigation:)]) {
                WKNativeLogMethod(delegate, @selector(webView:didFinishNavigation:));
                [delegate webView:self didFinishNavigation:navigation];
            }
        }
    } else {
        [_nativeBridge invalidate];
        [self _nativeUnavailable];
    }
    [delegate release];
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
