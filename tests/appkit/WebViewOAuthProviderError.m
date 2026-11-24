#import <AppKit/AppKit.h>
#import <WebKit/WebKit.h>
#import "OfficeOAuthOwned.h"
#include <dlfcn.h>
#include <stdio.h>
#include <string.h>

@interface NSObject (OwnedProviderErrorAPI)
- (void)startWithCompletionHandler:(void (^)(NSURL *, NSError *))handler;
- (NSWindow *)window;
- (void)webView:(WKWebView *)view decidePolicyForNavigationResponse:(WKNavigationResponse *)response
    decisionHandler:(void (^)(WKNavigationResponsePolicy))handler;
@end

// Observe policy without replacing Office's decisions. This process uses an
// empty ephemeral store and prompt=none; no account input or credential is used.
@interface ProviderErrorPolicy : NSObject <WKNavigationDelegate> {
@public
    id controller;
    NSUInteger policies, callbackResponses;
}
@end
@implementation ProviderErrorPolicy
- (BOOL)respondsToSelector:(SEL)selector {
    return [super respondsToSelector:selector] || [controller respondsToSelector:selector];
}
- (id)forwardingTargetForSelector:(SEL)selector {
    return [controller respondsToSelector:selector] ? controller : [super forwardingTargetForSelector:selector];
}
- (void)webView:(WKWebView *)view decidePolicyForNavigationAction:(WKNavigationAction *)action
    decisionHandler:(void (^)(WKNavigationActionPolicy))handler {
    ++policies;
    [controller webView:view decidePolicyForNavigationAction:action decisionHandler:handler];
}
- (void)webView:(WKWebView *)view decidePolicyForNavigationResponse:(WKNavigationResponse *)response
    decisionHandler:(void (^)(WKNavigationResponsePolicy))handler {
    NSURL *url = response.response.URL;
    if ([url.host isEqualToString:@"login.microsoftonline.com"] &&
        [url.path isEqualToString:@"/common/oauth2/nativeclient"])
        ++callbackResponses;
    [controller webView:view decidePolicyForNavigationResponse:response decisionHandler:handler];
}
@end

int main(int argc, char **argv) {
    setvbuf(stdout, NULL, _IOLBF, 0);
    @autoreleasepool {
        if (argc != 3 || (strcmp(argv[2], "common") && strcmp(argv[2], "consumers")) ||
            !dlopen(argv[1], RTLD_NOW | RTLD_GLOBAL)) return 2;
        BOOL consumer = !strcmp(argv[2], "consumers");
        NSBundle *office = [NSBundle bundleWithPath:
            @"/Applications/Microsoft Word 16.113.4.app/Contents/Frameworks/mso30.framework"];
        Class type = [office load] ? NSClassFromString(@"MSAIOAuth2EmbeddedWebviewController") : Nil;
        if (!type) return 2;
        NSURL *end = [NSURL URLWithString:@"https://login.microsoftonline.com/common/oauth2/nativeclient"];
        NSURLComponents *start = [NSURLComponents componentsWithString:consumer ?
            @"https://login.microsoftonline.com/consumers/oauth2/v2.0/authorize" :
            @"https://login.microsoftonline.com/common/oauth2/authorize"];
        NSString *state = @"owned-provider-error-1103";
        start.queryItems = @[
            [NSURLQueryItem queryItemWithName:@"client_id" value:@"d3590ed6-52b3-4102-aeff-aad2292ab01c"],
            [NSURLQueryItem queryItemWithName:@"redirect_uri" value:end.absoluteString],
            [NSURLQueryItem queryItemWithName:@"response_type" value:@"code"],
            [NSURLQueryItem queryItemWithName:consumer ? @"scope" : @"resource"
                value:consumer ? @"openid profile" : @"https://graph.microsoft.com/"],
            [NSURLQueryItem queryItemWithName:@"prompt" value:@"none"],
            [NSURLQueryItem queryItemWithName:@"state" value:state]
        ];

        [NSApplication sharedApplication];
        WKWebViewConfiguration *config = [[[NSClassFromString(@"WKWebViewConfiguration") alloc] init] autorelease];
        config.websiteDataStore = [NSClassFromString(@"WKWebsiteDataStore") nonPersistentDataStore];
        config.applicationNameForUserAgent = @"PKeyAuth/1.0";
        WKWebView *view = [[NSClassFromString(@"WKWebView") alloc]
            initWithFrame:NSMakeRect(0, 0, 580, 672) configuration:config];
        id controller = ownedOAuthController(type, start.URL, end, view);
        ProviderErrorPolicy *observer = [[ProviderErrorPolicy alloc] init];
        observer->controller = controller;
        __block NSUInteger completions = 0;
        __block BOOL expectedError = NO, onMain = NO, closed = NO;
        [controller startWithCompletionHandler:^(NSURL *callback, NSError *error) {
            ++completions;
            NSMutableDictionary *result = [NSMutableDictionary dictionary];
            for (NSURLQueryItem *item in [NSURLComponents componentsWithURL:callback
                    resolvingAgainstBaseURL:NO].queryItems) {
                if (item.value) result[item.name] = item.value;
            }
            expectedError = !error && [result[@"state"] isEqualToString:state] &&
                result[@"error"] &&
                [@[@"login_required", @"interaction_required", @"consent_required"]
                    containsObject:result[@"error"]] && !result[@"code"];
            onMain = [NSThread isMainThread];
            closed = ![[controller window] isVisible];
        }];
        view.navigationDelegate = observer;
        NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:30];
        while (!completions && [deadline timeIntervalSinceNow] > 0) {
            NSEvent *event = [NSApp nextEventMatchingMask:NSAnyEventMask
                untilDate:[NSDate dateWithTimeIntervalSinceNow:.02] inMode:NSDefaultRunLoopMode dequeue:YES];
            if (event) [NSApp sendEvent:event];
            [NSApp updateWindows];
        }
        BOOL passed = completions == 1 && expectedError && onMain && closed &&
            observer->policies > 1 && observer->callbackResponses == 0;
        printf("OAUTH PROVIDER ERROR completions=%lu expectedError=%d mainThread=%d closed=%d policies=%lu callbackResponses=%lu passed=%d\n",
            completions, expectedError, onMain, closed, observer->policies, observer->callbackResponses, passed);
        view.navigationDelegate = nil;
        [controller release];
        [view release];
        [observer release];
        return passed ? 0 : 1;
    }
}
