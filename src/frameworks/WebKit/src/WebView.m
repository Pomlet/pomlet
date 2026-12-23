#import <WebKit/WebFrameLoadDelegate.h>
#import <WebKit/WebPolicyDelegate.h>
#import <WebKit/WKNavigationAction.h>
#import <WebKit/WKNavigationDelegate.h>
#import <WebKit/WKWebView.h>
#import "WebViewInternal.h"
#import "WKStubForwarding.h"

NSString *WebElementImageKey = @"WebElementImage";
NSString *WebElementImageURLKey = @"WebElementImageURL";
NSString *WebElementLinkLabelKey = @"WebElementLinkLabel";
NSString *WebElementLinkTargetFrameKey = @"WebElementTargetFrame";
NSString *WebElementLinkTitleKey = @"WebElementLinkTitle";
NSString *WebElementLinkURLKey = @"WebElementLinkURL";

NSString *const WebViewDidChangeSelectionNotification = @"WebViewDidChangeSelectionNotification";

NSString *WebViewProgressStartedNotification = @"WebProgressStartedNotification";
NSString *WebViewProgressEstimateChangedNotification = @"WebProgressEstimateChangedNotification";
NSString *WebViewProgressFinishedNotification = @"WebProgressFinishedNotification";

NSString *WebElementDOMNodeKey = @"WebElementDOMNode";
NSString *WebElementFrameKey = @"WebElementFrame";
NSString *WebElementIsSelectedKey = @"WebElementIsSelected";

// Class stub: Darling's WebKit has no legacy HTML view, so -isKindOfClass: checks against it fail.
@implementation WebHTMLView
@end

// Answers one navigation policy question once, the first time the policy delegate decides.
@interface WebNavigationPolicyListener : NSObject <WebPolicyDecisionListener>
- (instancetype)initWithDecisionHandler:(void (^)(WKNavigationActionPolicy))decisionHandler;
@end

@implementation WebNavigationPolicyListener {
    void (^_decisionHandler)(WKNavigationActionPolicy);
}

- (instancetype)initWithDecisionHandler:(void (^)(WKNavigationActionPolicy))decisionHandler {
    if ((self = [super init]))
        _decisionHandler = [decisionHandler copy];
    return self;
}

- (void)_decide:(WKNavigationActionPolicy)policy {
    void (^decisionHandler)(WKNavigationActionPolicy) = _decisionHandler;
    _decisionHandler = nil;
    if (decisionHandler)
        decisionHandler(policy);
}

- (void)use {
    [self _decide:WKNavigationActionPolicyAllow];
}

- (void)download {
    [self _decide:WKNavigationActionPolicyDownload];
}

- (void)ignore {
    [self _decide:WKNavigationActionPolicyCancel];
}

@end

// Reports the WKWebView's navigations to the web view's frame load and policy delegates as
// loads of its main frame.
@interface WebViewNavigationBridge : NSObject <WKNavigationDelegate>
- (instancetype)initWithWebView:(WebView *)webView;
@end

@implementation WebViewNavigationBridge {
    __unsafe_unretained WebView *_webView;
}

- (instancetype)initWithWebView:(WebView *)webView {
    if ((self = [super init]))
        _webView = webView;
    return self;
}

static WebNavigationType WebNavigationTypeFromWK(WKNavigationType type) {
    switch (type) {
    case WKNavigationTypeLinkActivated:
        return WebNavigationTypeLinkClicked;
    case WKNavigationTypeFormSubmitted:
        return WebNavigationTypeFormSubmitted;
    case WKNavigationTypeBackForward:
        return WebNavigationTypeBackForward;
    case WKNavigationTypeReload:
        return WebNavigationTypeReload;
    case WKNavigationTypeFormResubmitted:
        return WebNavigationTypeFormResubmitted;
    default:
        return WebNavigationTypeOther;
    }
}

- (void)webView:(WKWebView *)engine decidePolicyForNavigationAction:(WKNavigationAction *)action decisionHandler:(void (^)(WKNavigationActionPolicy))decisionHandler {
    id delegate = _webView.policyDelegate;
    if (![delegate respondsToSelector:@selector(webView:decidePolicyForNavigationAction:request:frame:decisionListener:)]) {
        decisionHandler(WKNavigationActionPolicyAllow);
        return;
    }

    NSMutableDictionary *information = [NSMutableDictionary dictionary];
    WebNavigationType type = WebNavigationTypeFromWK(action.navigationType);
    information[WebActionNavigationTypeKey] = @(type);
    information[WebActionModifierFlagsKey] = @(action.modifierFlags);
    if (type == WebNavigationTypeLinkClicked)
        information[WebActionButtonKey] = @(action.buttonNumber);
    if (action.request.URL)
        information[WebActionOriginalURLKey] = action.request.URL;

    WebNavigationPolicyListener *listener = [[WebNavigationPolicyListener alloc] initWithDecisionHandler:decisionHandler];
    [delegate webView:_webView decidePolicyForNavigationAction:information request:action.request
                frame:_webView.mainFrame decisionListener:listener];
}

- (void)webView:(WKWebView *)engine didStartProvisionalNavigation:(WKNavigation *)navigation {
    id delegate = _webView.frameLoadDelegate;
    if ([delegate respondsToSelector:@selector(webView:didStartProvisionalLoadForFrame:)])
        [delegate webView:_webView didStartProvisionalLoadForFrame:_webView.mainFrame];
}

- (void)webView:(WKWebView *)engine didReceiveServerRedirectForProvisionalNavigation:(WKNavigation *)navigation {
    id delegate = _webView.frameLoadDelegate;
    if ([delegate respondsToSelector:@selector(webView:didReceiveServerRedirectForProvisionalLoadForFrame:)])
        [delegate webView:_webView didReceiveServerRedirectForProvisionalLoadForFrame:_webView.mainFrame];
}

- (void)webView:(WKWebView *)engine didFailProvisionalNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    id delegate = _webView.frameLoadDelegate;
    if ([delegate respondsToSelector:@selector(webView:didFailProvisionalLoadWithError:forFrame:)])
        [delegate webView:_webView didFailProvisionalLoadWithError:error forFrame:_webView.mainFrame];
}

- (void)webView:(WKWebView *)engine didCommitNavigation:(WKNavigation *)navigation {
    id delegate = _webView.frameLoadDelegate;
    if ([delegate respondsToSelector:@selector(webView:didCommitLoadForFrame:)])
        [delegate webView:_webView didCommitLoadForFrame:_webView.mainFrame];
}

- (void)webView:(WKWebView *)engine didFinishNavigation:(WKNavigation *)navigation {
    id delegate = _webView.frameLoadDelegate;
    if ([delegate respondsToSelector:@selector(webView:didFinishLoadForFrame:)])
        [delegate webView:_webView didFinishLoadForFrame:_webView.mainFrame];
}

- (void)webView:(WKWebView *)engine didFailNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    id delegate = _webView.frameLoadDelegate;
    if ([delegate respondsToSelector:@selector(webView:didFailLoadWithError:forFrame:)])
        [delegate webView:_webView didFailLoadWithError:error forFrame:_webView.mainFrame];
}

@end

// The legacy web view shows its main frame in a WebFrameView that fills it, whose document view
// is the WKWebView showing the pages. Archives keep the view's settings but not those subviews,
// which every initializer creates.
@implementation WebView {
    WKWebView *_engine;
    WebViewNavigationBridge *_navigationBridge;
    WebFrame *_mainFrame;
    WebFrameView *_frameView;
    NSString *_frameName;
    NSString *_groupName;
    WebPreferences *_preferences;
    BOOL _maintainsBackForwardList;
}

// The delegates are not retained, as the WebView reference documents.
@synthesize UIDelegate = _UIDelegate;
@synthesize resourceLoadDelegate = _resourceLoadDelegate;
@synthesize downloadDelegate = _downloadDelegate;
@synthesize frameLoadDelegate = _frameLoadDelegate;
@synthesize policyDelegate = _policyDelegate;
@synthesize editingDelegate = _editingDelegate;

WK_FORWARD_UNIMPLEMENTED_SELECTORS

- (instancetype)initWithFrame:(NSRect)frame {
    return [self initWithFrame:frame frameName:nil groupName:nil];
}

- (instancetype)initWithFrame:(NSRect)frame frameName:(NSString *)frameName groupName:(NSString *)groupName {
    if ((self = [super initWithFrame:frame])) {
        _maintainsBackForwardList = YES;
        [self _setUpWithFrameName:frameName groupName:groupName];
    }
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder {
    if (!(self = [super initWithCoder:coder]))
        return nil;

    for (NSView *view in [self.subviews copy])
        [view removeFromSuperview];

    id frameName = [coder decodeObjectForKey:@"FrameName"];
    id groupName = [coder decodeObjectForKey:@"GroupName"];
    id preferences = [coder decodeObjectForKey:@"Preferences"];
    if ([preferences isKindOfClass:[WebPreferences class]])
        _preferences = preferences;
    _maintainsBackForwardList = [coder decodeBoolForKey:@"UseBackForwardList"];
    [self _setUpWithFrameName:[frameName isKindOfClass:[NSString class]] ? frameName : nil
                    groupName:[groupName isKindOfClass:[NSString class]] ? groupName : nil];
    return self;
}

- (void)_setUpWithFrameName:(NSString *)frameName groupName:(NSString *)groupName {
    _frameName = [frameName copy];
    _groupName = [groupName copy];
    _engine = [[WKWebView alloc] initWithFrame:self.bounds];
    _navigationBridge = [[WebViewNavigationBridge alloc] initWithWebView:self];
    _engine.navigationDelegate = _navigationBridge;
    _mainFrame = [[WebFrame alloc] _initWithName:_frameName webView:self];
    _frameView = [[WebFrameView alloc] _initWithFrame:self.bounds webFrame:_mainFrame documentView:_engine];
    _frameView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [self addSubview:_frameView];
}

- (void)dealloc {
    _engine.navigationDelegate = nil;
    [_mainFrame _detachFromWebView];
    [_frameView _detachFromWebFrame];
}

- (WebFrameView *)_frameView {
    return _frameView;
}

- (WKWebView *)_engine {
    return _engine;
}

- (WebFrame *)mainFrame {
    return _mainFrame;
}

- (void)encodeWithCoder:(NSCoder *)coder {
    [_frameView removeFromSuperview];
    [super encodeWithCoder:coder];
    [self addSubview:_frameView];

    [coder encodeObject:_frameName forKey:@"FrameName"];
    [coder encodeObject:_groupName forKey:@"GroupName"];
    [coder encodeObject:_preferences forKey:@"Preferences"];
    [coder encodeBool:_maintainsBackForwardList forKey:@"UseBackForwardList"];
}

- (NSString *)groupName {
    return _groupName;
}

- (void)setGroupName:(NSString *)groupName {
    _groupName = [groupName copy];
}

- (WebPreferences *)preferences {
    return _preferences ?: [WebPreferences standardPreferences];
}

- (void)setPreferences:(WebPreferences *)preferences {
    _preferences = preferences;
}

- (void)setMaintainsBackForwardList:(BOOL)maintains {
    _maintainsBackForwardList = maintains;
}

@end
