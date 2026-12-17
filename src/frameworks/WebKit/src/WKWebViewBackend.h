/*
 Copyright (C) 2026 Lubos Dolezel
 Darling is free software under the GNU GPL version 3 or later.
*/

// The seam between WKWebView and whatever renders and runs the page. Not installed with the public
// headers. WKWebView implements the client side and owns one backend; a renderer replaces the
// default backend, which has no engine and fails every load, by registering its class with
// +[WKWebView _setBackendClass:] before views are created.
//
// All client callbacks, and all completion handlers, must be delivered on the main queue.

#import <WebKit/WKError.h>
#import <WebKit/WKFindConfiguration.h>
#import <WebKit/WKFindResult.h>
#import <WebKit/WKContentWorld.h>
#import <WebKit/WKFrameInfo.h>
#import <WebKit/WKNavigation.h>
#import <WebKit/WKNavigationAction.h>
#import <WebKit/WKNavigationResponse.h>
#import <WebKit/WKScriptMessage.h>
#import <WebKit/WKUserContentController.h>
#import <WebKit/WKWebView.h>
#import <WebKit/WKWebViewConfiguration.h>
#import <WebKit/WKWebsiteDataStore.h>

NS_ASSUME_NONNULL_BEGIN

// What a navigation was asked to load. Requests, HTML strings and data all carry the URL that the
// page would have: the request URL, the base URL, or about:blank.
@interface WKNavigation ()
@property (nonatomic, readonly, copy) NSURLRequest *request;
// Non-nil for loadHTMLString:, loadData: and loadFileURL: style navigations that have no network request.
@property (nullable, nonatomic, readonly, copy) NSData *contentData;
@property (nullable, nonatomic, readonly, copy) NSString *contentMIMEType;
@property (nullable, nonatomic, readonly, copy) NSString *contentEncodingName;
- (instancetype)initWithRequest:(NSURLRequest *)request;
- (instancetype)initWithRequest:(NSURLRequest *)request contentData:(nullable NSData *)data MIMEType:(nullable NSString *)MIMEType encodingName:(nullable NSString *)encodingName;
@end

@interface WKScriptMessage ()
- (instancetype)initWithBody:(id)body name:(NSString *)name webView:(nullable WKWebView *)webView;
@end

@interface WKUserContentController ()
// Registered handlers by name; a backend delivers a page's message to the handler of that name.
@property (nonatomic, readonly) NSDictionary<NSString *, id <WKScriptMessageHandler>> *scriptMessageHandlers;
@end

@protocol WKWebViewBackendClient <NSObject>

- (void)backendDidStartProvisionalNavigation:(WKNavigation *)navigation;
- (void)backendDidFailProvisionalNavigation:(WKNavigation *)navigation error:(NSError *)error;
- (void)backendDidCommitNavigation:(WKNavigation *)navigation URL:(nullable NSURL *)URL;
- (void)backendDidFinishNavigation:(WKNavigation *)navigation;
- (void)backendDidFailNavigation:(WKNavigation *)navigation error:(NSError *)error;
- (void)backendDidChangeTitle:(nullable NSString *)title;
- (void)backendDidChangeEstimatedProgress:(double)progress;
- (void)backendDidChangeCanGoBack:(BOOL)canGoBack canGoForward:(BOOL)canGoForward;
- (void)backendDidReceiveScriptMessageBody:(id)body name:(NSString *)name;

// What a renderer that runs real pages also reports.
- (void)backendDidReceiveServerRedirectForProvisionalNavigation:(WKNavigation *)navigation;
// The page started a navigation itself, through a link, a form or a script. The backend reports
// its progress like that of a navigation the client started.
- (void)backendDidBeginNavigation:(WKNavigation *)navigation;
// The engine replaced a navigation that had not ended and reports nothing more for it.
- (void)backendDidAbandonNavigation:(WKNavigation *)navigation;
// The page's URL changed outside a commit, for example through a redirect or history.pushState.
- (void)backendDidChangeURL:(nullable NSURL *)URL;
// The handlers may be called once, on any thread; the backend applies the first decision.
- (void)backendDecidePolicyForNavigationAction:(WKNavigationAction *)action decisionHandler:(void (^)(WKNavigationActionPolicy))decisionHandler;
- (void)backendDecidePolicyForNavigationResponse:(WKNavigationResponse *)response decisionHandler:(void (^)(WKNavigationResponsePolicy))decisionHandler;

@end

@interface WKFindResult ()
- (instancetype)_initWithMatchFound:(BOOL)matchFound;
@end

@protocol WKWebViewBackend <NSObject>

// The configuration is the web view's own copy.
- (instancetype)initWithClient:(id <WKWebViewBackendClient>)client configuration:(WKWebViewConfiguration *)configuration;

// Begins the navigation. Progress is reported through the client, asynchronously.
- (void)startNavigation:(WKNavigation *)navigation;
- (void)stopLoading;
// The navigation started, or nil when there is nothing to go back, forward or reload to.
- (nullable WKNavigation *)goBack;
- (nullable WKNavigation *)goForward;
- (nullable WKNavigation *)reload;

// Results are delivered to the handlers, if any, on the main queue. A nil frame is the main frame.
- (void)evaluateJavaScript:(NSString *)script inFrame:(nullable WKFrameInfo *)frame inContentWorld:(WKContentWorld *)contentWorld completionHandler:(void (^ _Nullable)(id _Nullable result, NSError * _Nullable error))completionHandler;
- (void)callAsyncJavaScript:(NSString *)functionBody arguments:(nullable NSDictionary<NSString *, id> *)arguments inFrame:(nullable WKFrameInfo *)frame inContentWorld:(WKContentWorld *)contentWorld completionHandler:(void (^ _Nullable)(id _Nullable result, NSError * _Nullable error))completionHandler;
- (void)findString:(NSString *)string withConfiguration:(WKFindConfiguration *)configuration completionHandler:(void (^)(WKFindResult *result))completionHandler;

// The web view is going away; drop anything pending and make no further client calls.
- (void)invalidate;

@optional

// A backend that draws into a native child window follows the view's window,
// frame and visibility through these.
- (void)webView:(WKWebView *)webView willMoveToWindow:(nullable NSWindow *)window;
- (void)webViewDidMoveToWindow:(WKWebView *)webView;
- (void)webViewDidChangeGeometry:(WKWebView *)webView;

// A backend that renders offscreen draws the page into the view and takes the
// view's input. It returns NO for events it leaves to NSView.
- (void)webView:(WKWebView *)webView drawRect:(NSRect)rect;
- (BOOL)webView:(WKWebView *)webView handleEvent:(NSEvent *)event;
- (void)webView:(WKWebView *)webView didChangeFirstResponder:(BOOL)firstResponder;

// NO leaves transparent what the page itself does not paint.
- (void)webView:(WKWebView *)webView setDrawsBackground:(BOOL)drawsBackground;

@end

@interface WKWebView (WKWebViewBackendSelection)
+ (void)_setBackendClass:(nullable Class <WKWebViewBackend>)backendClass;
@end

// The backend used when no renderer is registered: no page can be loaded or scripted.
@interface WKUnavailableWebViewBackend : NSObject <WKWebViewBackend>
@end

// The seam between WKWebsiteDataStore and the renderer's storage. Without a
// registered class a store holds nothing and every removal completes at once.
@protocol WKWebsiteDataStoreBackend <NSObject>

// The default store is persistent with identifier 0; every non-persistent store has its own nonzero one.
- (instancetype)initPersistent:(BOOL)persistent identifier:(uint64_t)identifier;
// The handler runs once, on the main queue.
- (void)removeDataOfTypes:(NSSet<NSString *> *)dataTypes modifiedSince:(NSDate *)date completionHandler:(void (^)(void))completionHandler;

@end

@interface WKWebsiteDataStore (WKWebsiteDataStoreBackend)
// Registered before stores are created, like +[WKWebView _setBackendClass:].
+ (void)_setBackendClass:(nullable Class <WKWebsiteDataStoreBackend>)backendClass;
@property (nonatomic, readonly) uint64_t _identifier;
// Created on first use; nil when no backend class is registered.
@property (nullable, nonatomic, readonly) id <WKWebsiteDataStoreBackend> _backend;
@end

NS_ASSUME_NONNULL_END
