#import <Foundation/Foundation.h>

typedef NS_ENUM(NSInteger, WKContentMode) {
    WKContentModeRecommended,
    WKContentModeMobile,
    WKContentModeDesktop,
};

@interface WKWebpagePreferences : NSObject <NSCopying, NSCoding> {
    BOOL _allowsContentJavaScript;
    BOOL _lockdownModeEnabled;
    WKContentMode _preferredContentMode;
}
@property(nonatomic) BOOL allowsContentJavaScript;
@property(nonatomic, getter=isLockdownModeEnabled) BOOL lockdownModeEnabled;
@property(nonatomic) WKContentMode preferredContentMode;
@end
