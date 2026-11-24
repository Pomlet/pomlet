#import <WebKit/WKWebpagePreferences.h>

@implementation WKWebpagePreferences
@synthesize allowsContentJavaScript = _allowsContentJavaScript;
@synthesize lockdownModeEnabled = _lockdownModeEnabled;
@synthesize preferredContentMode = _preferredContentMode;

- (instancetype)init {
    if ((self = [super init]))
        _allowsContentJavaScript = YES;
    return self;
}

- (id)copyWithZone:(NSZone *)zone {
    WKWebpagePreferences *copy = [[[self class] allocWithZone:zone] init];
    copy.allowsContentJavaScript = _allowsContentJavaScript;
    copy.lockdownModeEnabled = _lockdownModeEnabled;
    copy.preferredContentMode = _preferredContentMode;
    return copy;
}

- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [self init])) {
        if ([coder containsValueForKey:@"WKAllowsContentJavaScript"])
            _allowsContentJavaScript = [coder decodeBoolForKey:@"WKAllowsContentJavaScript"];
        _lockdownModeEnabled = [coder decodeBoolForKey:@"WKLockdownModeEnabled"];
        _preferredContentMode = [coder decodeIntegerForKey:@"WKPreferredContentMode"];
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeBool:_allowsContentJavaScript forKey:@"WKAllowsContentJavaScript"];
    [coder encodeBool:_lockdownModeEnabled forKey:@"WKLockdownModeEnabled"];
    [coder encodeInteger:_preferredContentMode forKey:@"WKPreferredContentMode"];
}
@end
