#import <AppKit/AppKit.h>
#import <WebKit/WKWebView.h>
#import <WebKit/WKWebViewConfiguration.h>
#import <WebKit/WKWebpagePreferences.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    @autoreleasepool {
        if (![WKWebView isSubclassOfClass:[NSView class]]) {
            puts("WKWebView is not an NSView");
            return 2;
        }

        NSView *parent = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 400, 300)];
        WKWebViewConfiguration *configuration = [[[WKWebViewConfiguration alloc] init] autorelease];
        configuration.applicationNameForUserAgent = @"Fixture";
        configuration.defaultWebpagePreferences.preferredContentMode = WKContentModeDesktop;
        configuration.defaultWebpagePreferences.allowsContentJavaScript = NO;
        WKWebView *view = [[WKWebView alloc] initWithFrame:NSMakeRect(11, 17, 200, 120) configuration:configuration];
        configuration.applicationNameForUserAgent = @"Changed";
        configuration.defaultWebpagePreferences.preferredContentMode = WKContentModeMobile;
        configuration.defaultWebpagePreferences.allowsContentJavaScript = YES;
        BOOL copied = view.configuration != configuration &&
            [view.configuration.applicationNameForUserAgent isEqual:@"Fixture"] &&
            view.configuration.defaultWebpagePreferences.preferredContentMode == WKContentModeDesktop &&
            !view.configuration.defaultWebpagePreferences.allowsContentJavaScript;
        [parent addSubview:view];
        BOOL signature = strcmp([[view methodSignatureForSelector:@selector(frame)] methodReturnType],
                                @encode(NSRect)) == 0;
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        NSData *archive = [NSKeyedArchiver archivedDataWithRootObject:parent];
        NSView *decoded = [NSKeyedUnarchiver unarchiveObjectWithData:archive];
#pragma clang diagnostic pop
        WKWebView *child = decoded.subviews.count == 1 ? [decoded.subviews objectAtIndex:0] : nil;
        BOOL hierarchy = [child isKindOfClass:[WKWebView class]] && child.superview == decoded;
        BOOL geometry = child && NSEqualRects(child.frame, NSMakeRect(11, 17, 200, 120));
        BOOL restored = hierarchy && [child.configuration.applicationNameForUserAgent isEqual:@"Fixture"] &&
            child.configuration.defaultWebpagePreferences.preferredContentMode == WKContentModeDesktop &&
            !child.configuration.defaultWebpagePreferences.allowsContentJavaScript;
        configuration.defaultWebpagePreferences = nil;
        BOOL defaults = configuration.defaultWebpagePreferences != nil &&
            configuration.defaultWebpagePreferences.allowsContentJavaScript &&
            configuration.defaultWebpagePreferences.preferredContentMode == WKContentModeRecommended;
        printf("WKWebView coding: hierarchy=%d geometry=%d inheritedSignature=%d copied=%d restored=%d defaults=%d\n",
               hierarchy, geometry, signature, copied, restored, defaults);
        [view release];
        [parent release];
        return hierarchy && geometry && signature && copied && restored && defaults ? 0 : 2;
    }
}
