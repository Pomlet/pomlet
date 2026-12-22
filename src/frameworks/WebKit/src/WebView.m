#import <WebKit/WebView.h>
#import <WebKit/WKWebView.h>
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

// The legacy web view shows its pages in a WKWebView that fills it. Archives keep the view's
// settings but not that subview, which every initializer creates.
@implementation WebView {
    WKWebView *_engine;
    NSString *_frameName;
    NSString *_groupName;
    WebPreferences *_preferences;
    BOOL _maintainsBackForwardList;
}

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
    _engine.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [self addSubview:_engine];
}

- (void)encodeWithCoder:(NSCoder *)coder {
    [_engine removeFromSuperview];
    [super encodeWithCoder:coder];
    [self addSubview:_engine];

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
