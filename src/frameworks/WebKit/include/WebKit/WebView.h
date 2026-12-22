#import <Cocoa/Cocoa.h>
#import <WebKit/WebPreferences.h>

extern NSString *WebElementImageKey;
extern NSString *WebElementImageURLKey;
extern NSString *WebElementLinkLabelKey;
extern NSString *WebElementLinkTargetFrameKey;
extern NSString *WebElementLinkTitleKey;
extern NSString *WebElementLinkURLKey;
extern NSString *WebElementDOMNodeKey;
extern NSString *WebElementFrameKey;
extern NSString *WebElementIsSelectedKey;

extern NSString *WebActionElementKey;
extern NSString *WebActionModifierFlagsKey;
extern NSString *WebActionOriginalURLKey;

@interface WebHTMLView : NSObject
@end

@class WebPreferences;

@interface WebView : NSView <NSCoding>
- (instancetype)initWithFrame:(NSRect)frame frameName:(NSString *)frameName groupName:(NSString *)groupName;
- (void)setMaintainsBackForwardList:(BOOL)flag;
@property (nonatomic, copy) NSString *groupName;
@property (nonatomic, strong) WebPreferences *preferences;
@end

extern NSString *const WebViewDidChangeSelectionNotification;

extern NSString *WebViewProgressStartedNotification;
extern NSString *WebViewProgressEstimateChangedNotification;
extern NSString *WebViewProgressFinishedNotification;
