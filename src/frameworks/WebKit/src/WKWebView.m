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
#import <WebKit/WKBackForwardList.h>
#import "WKWebViewBackend.h"
#import "WKStubForwarding.h"
#import "WKNativeDiagnostics.h"
#import <objc/runtime.h>

// The new implementation is 64-bit only, like WebKit2 on macOS; the 32-bit slice keeps the stub.
#if __LP64__

static Class <WKWebViewBackend> gBackendClass;

@interface WKNavigationAction (WebView)
- (void)_setWebView:(WKWebView *)webView;
@end

@interface WKWebView () <WKWebViewBackendClient>
@property (nullable, nonatomic, readwrite, copy) NSString *title;
@property (nullable, nonatomic, readwrite, copy) NSURL *URL;
@property (nonatomic, readwrite, getter=isLoading) BOOL loading;
@property (nonatomic, readwrite) double estimatedProgress;
@property (nonatomic, readwrite) BOOL canGoBack;
@property (nonatomic, readwrite) BOOL canGoForward;
@end

@implementation WKWebView {
    WKWebViewConfiguration *_configuration;
    id <WKWebViewBackend> _backend;
    WKBackForwardList *_backForwardList;
    // The URL of the committed page, which is what URL reports once nothing is loading.
    NSURL *_committedURL;
    NSUInteger _pendingNavigationCount;
    BOOL _drawsBackground;
}

@synthesize navigationDelegate = _navigationDelegate;
@synthesize UIDelegate = _UIDelegate;
@synthesize title = _title;
@synthesize URL = _URL;
@synthesize loading = _loading;
@synthesize estimatedProgress = _estimatedProgress;
@synthesize canGoBack = _canGoBack;
@synthesize canGoForward = _canGoForward;
@synthesize allowsBackForwardNavigationGestures = _allowsBackForwardNavigationGestures;
@synthesize customUserAgent = _customUserAgent;
@synthesize allowsLinkPreview = _allowsLinkPreview;
@synthesize allowsMagnification = _allowsMagnification;
@synthesize pageZoom = _pageZoom;
@synthesize inspectable = _inspectable;

+ (void)_setBackendClass:(Class <WKWebViewBackend>)backendClass {
    gBackendClass = backendClass;
}

- (instancetype)initWithFrame:(NSRect)frame configuration:(WKWebViewConfiguration *)configuration {
    if ((self = [super initWithFrame:frame])) {
        [self _setUpWithConfiguration:configuration];
    }
    return self;
}

- (instancetype)initWithFrame:(NSRect)frame {
    return [self initWithFrame:frame configuration:[WKWebViewConfiguration new]];
}

// Pomlet: an archived web view keeps its configuration.
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) {
        [self _setUpWithConfiguration:[coder decodeObjectForKey:@"WKConfiguration"]];
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder {
    [super encodeWithCoder:coder];
    [coder encodeObject:_configuration forKey:@"WKConfiguration"];
}

- (void)_setUpWithConfiguration:(WKWebViewConfiguration *)configuration {
    _configuration = [(configuration ?: [WKWebViewConfiguration new]) copy];
    _title = @"";
    _allowsLinkPreview = YES;
    _pageZoom = 1.0;
    _drawsBackground = YES;
    Class cls = gBackendClass ?: [WKUnavailableWebViewBackend class];
    _backend = [[cls alloc] initWithClient:self configuration:_configuration];
}

- (void)dealloc {
    [_backend invalidate];
}

- (BOOL)isFlipped {
    return YES;
}

- (WKWebViewConfiguration *)configuration {
    return [_configuration copy];
}

- (WKBackForwardList *)backForwardList {
    if (!_backForwardList) {
        _backForwardList = [WKBackForwardList new];
    }
    return _backForwardList;
}

- (BOOL)hasOnlySecureContent {
    return NO;
}

- (SecTrustRef)serverTrust {
    return NULL;
}

#pragma mark - State

// The observable properties announce a change only when the value actually changes.
- (void)_updateURL:(NSURL *)URL {
    if (_URL != URL && ![_URL isEqual:URL]) {
        self.URL = URL;
    }
}

- (void)_updateLoading:(BOOL)loading {
    if (_loading != loading) {
        self.loading = loading;
    }
}

- (void)_updateEstimatedProgress:(double)progress {
    if (_estimatedProgress != progress) {
        self.estimatedProgress = progress;
    }
}

#pragma mark - Loading

// Records a navigation as in progress: the page reports loading and the URL it is going to.
- (WKNavigation *)_beginNavigation:(WKNavigation *)navigation {
    _pendingNavigationCount++;
    [self _updateLoading:YES];
    [self _updateURL:navigation.request.URL];
    if (_estimatedProgress < 0.1) {
        [self _updateEstimatedProgress:0.1];
    }
    [_backend startNavigation:navigation];
    return navigation;
}

// Called when a navigation has ended, however it ended.
- (void)_endNavigationWithProgress:(double)progress {
    if (_pendingNavigationCount > 0) {
        _pendingNavigationCount--;
    }
    if (_pendingNavigationCount == 0) {
        [self _updateEstimatedProgress:progress];
        [self _updateLoading:NO];
        [self _updateURL:_committedURL];
    }
}

- (WKNavigation *)loadRequest:(NSURLRequest *)request {
    WKNativeLogMethod(self, _cmd);
    return [self _beginNavigation:[[WKNavigation alloc] initWithRequest:request]];
}

- (WKNavigation *)loadFileURL:(NSURL *)URL allowingReadAccessToURL:(NSURL *)readAccessURL {
    return [self _beginNavigation:[[WKNavigation alloc] initWithRequest:[NSURLRequest requestWithURL:URL]]];
}

- (WKNavigation *)loadHTMLString:(NSString *)string baseURL:(NSURL *)baseURL {
    WKNativeLogMethod(self, _cmd);
    NSData *data = [string dataUsingEncoding:NSUTF8StringEncoding];
    return [self loadData:data MIMEType:@"text/html" characterEncodingName:@"UTF-8" baseURL:baseURL];
}

- (WKNavigation *)loadData:(NSData *)data MIMEType:(NSString *)MIMEType characterEncodingName:(NSString *)characterEncodingName baseURL:(NSURL *)baseURL {
    NSURL *URL = baseURL ?: [NSURL URLWithString:@"about:blank"];
    WKNavigation *navigation = [[WKNavigation alloc] initWithRequest:[NSURLRequest requestWithURL:URL]
                                                         contentData:data
                                                            MIMEType:MIMEType
                                                        encodingName:characterEncodingName];
    return [self _beginNavigation:navigation];
}

- (WKNavigation *)goToBackForwardListItem:(WKBackForwardListItem *)item {
    return nil;
}

- (WKNavigation *)goBack {
    WKNavigation *navigation = [_backend goBack];
    return navigation ? [self _beginNavigation:navigation] : nil;
}

- (WKNavigation *)goForward {
    WKNavigation *navigation = [_backend goForward];
    return navigation ? [self _beginNavigation:navigation] : nil;
}

- (WKNavigation *)reload {
    WKNavigation *navigation = [_backend reload];
    return navigation ? [self _beginNavigation:navigation] : nil;
}

- (WKNavigation *)reloadFromOrigin {
    return [self reload];
}

- (void)stopLoading {
    [_backend stopLoading];
    _pendingNavigationCount = 0;
    [self _updateEstimatedProgress:0];
    [self _updateLoading:NO];
    [self _updateURL:_committedURL];
}

- (void)evaluateJavaScript:(NSString *)javaScriptString completionHandler:(void (^)(id, NSError *))completionHandler {
    [self evaluateJavaScript:javaScriptString inFrame:nil inContentWorld:WKContentWorld.pageWorld completionHandler:completionHandler];
}

- (void)evaluateJavaScript:(NSString *)javaScriptString inFrame:(WKFrameInfo *)frame inContentWorld:(WKContentWorld *)contentWorld completionHandler:(void (^)(id, NSError *))completionHandler {
    [_backend evaluateJavaScript:javaScriptString inFrame:frame inContentWorld:contentWorld completionHandler:completionHandler];
}

- (void)callAsyncJavaScript:(NSString *)functionBody arguments:(NSDictionary<NSString *, id> *)arguments inFrame:(WKFrameInfo *)frame inContentWorld:(WKContentWorld *)contentWorld completionHandler:(void (^)(id, NSError *))completionHandler {
    [_backend callAsyncJavaScript:functionBody arguments:arguments inFrame:frame inContentWorld:contentWorld completionHandler:completionHandler];
}

- (void)findString:(NSString *)string withConfiguration:(WKFindConfiguration *)configuration completionHandler:(void (^)(WKFindResult *))completionHandler {
    [_backend findString:string withConfiguration:configuration ?: [[WKFindConfiguration alloc] init] completionHandler:completionHandler];
}

#pragma mark - Actions

- (IBAction)goBack:(id)sender {
    [self goBack];
}

- (IBAction)goForward:(id)sender {
    [self goForward];
}

- (IBAction)reload:(id)sender {
    [self reload];
}

- (IBAction)reloadFromOrigin:(id)sender {
    [self reloadFromOrigin];
}

- (IBAction)stopLoading:(id)sender {
    [self stopLoading];
}

#pragma mark - WKWebViewBackendClient

- (void)backendDidStartProvisionalNavigation:(WKNavigation *)navigation {
    id <WKNavigationDelegate> delegate = self.navigationDelegate;
    if ([delegate respondsToSelector:@selector(webView:didStartProvisionalNavigation:)]) {
        [delegate webView:self didStartProvisionalNavigation:navigation];
    }
}

- (void)backendDidFailProvisionalNavigation:(WKNavigation *)navigation error:(NSError *)error {
    [self _endNavigationWithProgress:0];
    id <WKNavigationDelegate> delegate = self.navigationDelegate;
    if ([delegate respondsToSelector:@selector(webView:didFailProvisionalNavigation:withError:)]) {
        [delegate webView:self didFailProvisionalNavigation:navigation withError:error];
    }
}

- (void)backendDidCommitNavigation:(WKNavigation *)navigation URL:(NSURL *)URL {
    _committedURL = [URL copy];
    [self _updateURL:_committedURL];
    id <WKNavigationDelegate> delegate = self.navigationDelegate;
    if ([delegate respondsToSelector:@selector(webView:didCommitNavigation:)]) {
        [delegate webView:self didCommitNavigation:navigation];
    }
}

- (void)backendDidFinishNavigation:(WKNavigation *)navigation {
    [self _endNavigationWithProgress:1.0];
    id <WKNavigationDelegate> delegate = self.navigationDelegate;
    if ([delegate respondsToSelector:@selector(webView:didFinishNavigation:)]) {
        [delegate webView:self didFinishNavigation:navigation];
    }
}

- (void)backendDidFailNavigation:(WKNavigation *)navigation error:(NSError *)error {
    [self _endNavigationWithProgress:0];
    id <WKNavigationDelegate> delegate = self.navigationDelegate;
    if ([delegate respondsToSelector:@selector(webView:didFailNavigation:withError:)]) {
        [delegate webView:self didFailNavigation:navigation withError:error];
    }
}

- (void)backendDidChangeTitle:(NSString *)title {
    NSString *newTitle = title ?: @"";
    if (![_title isEqual:newTitle]) {
        self.title = newTitle;
    }
}

- (void)backendDidChangeEstimatedProgress:(double)progress {
    [self _updateEstimatedProgress:progress];
}

- (void)backendDidChangeCanGoBack:(BOOL)canGoBack canGoForward:(BOOL)canGoForward {
    if (_canGoBack != canGoBack) {
        self.canGoBack = canGoBack;
    }
    if (_canGoForward != canGoForward) {
        self.canGoForward = canGoForward;
    }
}

- (void)backendDidReceiveScriptMessageBody:(id)body name:(NSString *)name {
    id <WKScriptMessageHandler> handler = _configuration.userContentController.scriptMessageHandlers[name];
    if (handler) {
        WKScriptMessage *message = [[WKScriptMessage alloc] initWithBody:body name:name webView:self];
        [handler userContentController:_configuration.userContentController didReceiveScriptMessage:message];
    }
}

#pragma mark - Pomlet additions to the backend seam

- (void)backendDidReceiveServerRedirectForProvisionalNavigation:(WKNavigation *)navigation {
    id <WKNavigationDelegate> delegate = self.navigationDelegate;
    if ([delegate respondsToSelector:@selector(webView:didReceiveServerRedirectForProvisionalNavigation:)]) {
        [delegate webView:self didReceiveServerRedirectForProvisionalNavigation:navigation];
    }
}

- (void)backendDidBeginNavigation:(WKNavigation *)navigation {
    _pendingNavigationCount++;
    [self _updateEstimatedProgress:0];
    [self _updateLoading:YES];
}

- (void)backendDidAbandonNavigation:(WKNavigation *)navigation {
    [self _endNavigationWithProgress:_estimatedProgress];
}

- (void)backendDidChangeURL:(NSURL *)URL {
    [self _updateURL:URL];
    if (_pendingNavigationCount == 0) {
        _committedURL = [URL copy];
    }
}

- (void)backendDecidePolicyForNavigationAction:(WKNavigationAction *)action decisionHandler:(void (^)(WKNavigationActionPolicy))decisionHandler {
    [action _setWebView:self];
    id <WKNavigationDelegate> delegate = self.navigationDelegate;
    if ([delegate respondsToSelector:@selector(webView:decidePolicyForNavigationAction:preferences:decisionHandler:)]) {
        [delegate webView:self decidePolicyForNavigationAction:action preferences:_configuration.defaultWebpagePreferences
            decisionHandler:^(WKNavigationActionPolicy policy, WKWebpagePreferences *preferences) {
                decisionHandler(policy);
            }];
    } else if ([delegate respondsToSelector:@selector(webView:decidePolicyForNavigationAction:decisionHandler:)]) {
        [delegate webView:self decidePolicyForNavigationAction:action decisionHandler:decisionHandler];
    } else {
        decisionHandler(WKNavigationActionPolicyAllow);
    }
}

- (void)backendDecidePolicyForNavigationResponse:(WKNavigationResponse *)response decisionHandler:(void (^)(WKNavigationResponsePolicy))decisionHandler {
    id <WKNavigationDelegate> delegate = self.navigationDelegate;
    if ([delegate respondsToSelector:@selector(webView:decidePolicyForNavigationResponse:decisionHandler:)]) {
        [delegate webView:self decidePolicyForNavigationResponse:response decisionHandler:decisionHandler];
    } else {
        decisionHandler(WKNavigationResponsePolicyAllow);
    }
}

#pragma mark - Native view geometry (Pomlet)

- (void)viewWillMoveToWindow:(NSWindow *)window {
    [super viewWillMoveToWindow:window];
    if ([_backend respondsToSelector:@selector(webView:willMoveToWindow:)]) {
        [_backend webView:self willMoveToWindow:window];
    }
}

- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    if ([_backend respondsToSelector:@selector(webViewDidMoveToWindow:)]) {
        [_backend webViewDidMoveToWindow:self];
    }
}

- (void)_geometryDidChange {
    if ([_backend respondsToSelector:@selector(webViewDidChangeGeometry:)]) {
        [_backend webViewDidChangeGeometry:self];
    }
}

- (void)setFrameSize:(NSSize)size {
    [super setFrameSize:size];
    [self _geometryDidChange];
}

- (void)setFrameOrigin:(NSPoint)origin {
    [super setFrameOrigin:origin];
    [self _geometryDidChange];
}

- (void)setBounds:(NSRect)bounds {
    [super setBounds:bounds];
    [self _geometryDidChange];
}

- (void)viewDidHide {
    [super viewDidHide];
    [self _geometryDidChange];
}

- (void)viewDidUnhide {
    [super viewDidUnhide];
    [self _geometryDidChange];
}

// QUIRK: KVC key drawsBackground. WebKit's open-source WKWebViewPrivate.h declares
// _drawsBackground/_setDrawsBackground:, and key-value coding's documented accessor search
// (set<Key>:, then _set<Key>:) makes -setValue:forKey:@"drawsBackground" reach them. Widely used
// to make web views transparent; without the accessor KVC raises NSUndefinedKeyException.
// Evidence: public WebKit source and many third-party write-ups (tier 1/4), all macOS versions
// with WKWebView. Test: tests/src/wkwebview_draws_background_kvc.m
- (BOOL)_drawsBackground {
    return _drawsBackground;
}

- (void)_setDrawsBackground:(BOOL)drawsBackground {
    _drawsBackground = drawsBackground;
    if ([_backend respondsToSelector:@selector(webView:setDrawsBackground:)])
        [_backend webView:self setDrawsBackground:drawsBackground];
}

#pragma mark - Offscreen rendering and input

- (void)drawRect:(NSRect)rect {
    if ([_backend respondsToSelector:@selector(webView:drawRect:)]) {
        [_backend webView:self drawRect:rect];
    }
}

- (BOOL)acceptsFirstResponder {
    return YES;
}

- (BOOL)becomeFirstResponder {
    BOOL became = [super becomeFirstResponder];
    if (became && [_backend respondsToSelector:@selector(webView:didChangeFirstResponder:)]) {
        [_backend webView:self didChangeFirstResponder:YES];
    }
    return became;
}

- (BOOL)resignFirstResponder {
    BOOL resigned = [super resignFirstResponder];
    if (resigned && [_backend respondsToSelector:@selector(webView:didChangeFirstResponder:)]) {
        [_backend webView:self didChangeFirstResponder:NO];
    }
    return resigned;
}

- (BOOL)_backendHandlesEvent:(NSEvent *)event {
    return [_backend respondsToSelector:@selector(webView:handleEvent:)] && [_backend webView:self handleEvent:event];
}

#define WK_FORWARD_EVENT(selector) \
    - (void)selector(NSEvent *)event { \
        if (![self _backendHandlesEvent:event]) { \
            [super selector event]; \
        } \
    }

WK_FORWARD_EVENT(mouseDown:)
WK_FORWARD_EVENT(mouseUp:)
WK_FORWARD_EVENT(mouseDragged:)
WK_FORWARD_EVENT(rightMouseDown:)
WK_FORWARD_EVENT(rightMouseUp:)
WK_FORWARD_EVENT(rightMouseDragged:)
WK_FORWARD_EVENT(otherMouseDown:)
WK_FORWARD_EVENT(otherMouseUp:)
WK_FORWARD_EVENT(otherMouseDragged:)
WK_FORWARD_EVENT(mouseMoved:)
WK_FORWARD_EVENT(mouseEntered:)
WK_FORWARD_EVENT(mouseExited:)
WK_FORWARD_EVENT(cursorUpdate:)
WK_FORWARD_EVENT(scrollWheel:)
WK_FORWARD_EVENT(keyDown:)
WK_FORWARD_EVENT(keyUp:)
WK_FORWARD_EVENT(flagsChanged:)

#undef WK_FORWARD_EVENT

#pragma mark - Opt-in selector diagnostics (Pomlet)

// DARLING_WEBVIEW_SELECTOR_LOG records which missing selectors a client probes or calls, and the
// delegate methods and observations it sets up.
- (void)setNavigationDelegate:(id <WKNavigationDelegate>)delegate {
    WKNativeLogMethod(self, _cmd);
    WKNativeLogMethod(delegate, _cmd);
    if (getenv("DARLING_WEBVIEW_SELECTOR_LOG")) {
        for (Class type = [delegate class]; type && type != [NSObject class]; type = class_getSuperclass(type)) {
            unsigned count;
            Method *methods = class_copyMethodList(type, &count);
            for (unsigned i = 0; i < count; ++i) {
                const char *name = sel_getName(method_getName(methods[i]));
                if (!strncmp(name, "webView:", 8) || !strncmp(name, "observeValueForKeyPath:", 22)) {
                    WKNativeLogMethod(delegate, method_getName(methods[i]));
                }
            }
            free(methods);
        }
    }
    _navigationDelegate = delegate;
}

- (void)addObserver:(NSObject *)observer forKeyPath:(NSString *)keyPath options:(NSKeyValueObservingOptions)options context:(void *)context {
    WKNativeLogMethod(self, _cmd);
    if ([keyPath isEqualToString:@"loading"]) {
        WKNativeLogMethod(self, NSSelectorFromString(@"observe_loading"));
    }
    if ([keyPath isEqualToString:@"estimatedProgress"]) {
        WKNativeLogMethod(self, NSSelectorFromString(@"observe_estimatedProgress"));
    }
    [super addObserver:observer forKeyPath:keyPath options:options context:context];
}

- (void)setHidden:(BOOL)hidden {
    WKNativeLogMethod(self, _cmd);
    [super setHidden:hidden];
}

- (BOOL)respondsToSelector:(SEL)selector {
    BOOL available = [super respondsToSelector:selector];
    if (!available) {
        WKNativeLogMethod(self, selector);
    }
    return available;
}

+ (BOOL)instancesRespondToSelector:(SEL)selector {
    BOOL available = [super instancesRespondToSelector:selector];
    if (!available) {
        WKNativeLogMethod(self, selector);
    }
    return available;
}

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector {
    return [super methodSignatureForSelector: aSelector] ?: DarlingStubMethodSignature(aSelector);
}

- (void)forwardInvocation:(NSInvocation *)anInvocation {
    WKNativeLogInvocation(self, anInvocation);
    DarlingStubForwardInvocation(self, anInvocation);
}

+ (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector {
    return [super methodSignatureForSelector: aSelector] ?: DarlingStubMethodSignature(aSelector);
}

+ (void)forwardInvocation:(NSInvocation *)anInvocation {
    DarlingStubForwardInvocation(self, anInvocation);
}

@end

#else

// The properties and methods of the public headers have no implementation in the 32-bit stub.
#pragma clang diagnostic ignored "-Wobjc-property-implementation"
#pragma clang diagnostic ignored "-Wincomplete-implementation"

@implementation WKWebView

WK_FORWARD_UNIMPLEMENTED_SELECTORS

@end

#endif
