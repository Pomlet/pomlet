#import <AppKit/AppKit.h>
#import <WebKit/WKWebView.h>
#import <WebKit/WKWebViewConfiguration.h>
#include <dlfcn.h>
#include <stdio.h>

@protocol OfficeWebviewHost
- (id)initWithContext:(id)context;
- (BOOL)loadView:(NSError **)error;
- (WKWebView *)webView;
@end

int main(void)
{
    @autoreleasepool {
        void *library = dlopen("/Applications/Microsoft Word 16.113.4.app/Contents/Frameworks/ADAL4.framework/Versions/A/ADAL4", RTLD_LAZY | RTLD_GLOBAL);
        if (!library) {
            puts("OFFICE WEBVIEW library load failed");
            return 2;
        }

        [NSApplication sharedApplication];
        Class type = NSClassFromString(@"MSIDWebviewUIController");
        if (!type)
            return 3;

        @try {
            id<OfficeWebviewHost> host = [[[type alloc] initWithContext:nil] autorelease];
            NSError *error = nil;
            BOOL loaded = [host loadView:&error];
            WKWebView *view = [host webView];
            BOOL valid = loaded && error == nil && [view isKindOfClass:[WKWebView class]] &&
                view.superview != nil && view.frame.size.width > 0 && view.frame.size.height > 0 &&
                view.window.accessibilityIdentifier.length > 0 &&
                view.configuration.defaultWebpagePreferences != nil;
            printf("OFFICE WEBVIEW load=%d attached=%d configured=%d error=%ld pass=%d\n",
                loaded, view.superview != nil, view.configuration != nil, (long)error.code, valid);
            return valid ? 0 : 1;
        } @catch (NSException *exception) {
            printf("OFFICE WEBVIEW exception=%s\n", [[exception name] UTF8String]);
            return 4;
        }
    }
}
