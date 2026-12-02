#import <AppKit/AppKit.h>
#import <WebKit/WebKit.h>
#import "OfficeOAuthOwned.h"
#include <dlfcn.h>
#include <stdio.h>

static NSURL *completedURL;
static NSUInteger completions;

static void ownedComplete(id self, SEL selector, NSURL *url, NSError *error) {
    ++completions;
    [completedURL release];
    completedURL = [url retain];
}

@interface OAuthRedirectFixture : NSObject <WKNavigationDelegate> {
@public
    NSURL *startURI;
    NSString *expectedCallback;
    id controller;
    NSUInteger policies, matches;
    BOOL mainThread, failed;
}
@end

@implementation OAuthRedirectFixture
- (void)webView:(WKWebView *)view decidePolicyForNavigationAction:(WKNavigationAction *)action
    decisionHandler:(void (^)(WKNavigationActionPolicy))handler {
    ++policies;
    mainThread &= [NSThread isMainThread];
    NSUInteger before = completions;
    NSURL *url = action.request.URL;
    // The adapter's only policy substitution is for the two known cleartext
    // fixture pages. Callback requests remain entirely Office's decision.
    BOOL ordinaryFixture = [url.scheme isEqualToString:@"http"] &&
        [url.host isEqualToString:startURI.host] && [url.port isEqual:startURI.port] &&
        ([url.path isEqualToString:@"/authorize"] || [url.path isEqualToString:@"/login"] ||
         [url.path isEqualToString:@"/login-fragment"]);
    [controller webView:view decidePolicyForNavigationAction:action decisionHandler:^(NSInteger policy) {
        if (completions != before) {
            ++matches;
            failed |= completions != before + 1 || policy != WKNavigationActionPolicyCancel ||
                ![completedURL.absoluteString isEqualToString:expectedCallback];
        }
        handler(ordinaryFixture ? WKNavigationActionPolicyAllow : policy);
    }];
}
- (void)webView:(WKWebView *)view didFailProvisionalNavigation:(WKNavigation *)navigation
    withError:(NSError *)error {
    failed |= ![error.domain isEqualToString:NSURLErrorDomain] || error.code != NSURLErrorCancelled;
}
@end

int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc != 4 || !dlopen(argv[1], RTLD_NOW | RTLD_GLOBAL))
            return 2;
        NSURL *start = [NSURL URLWithString:[NSString stringWithUTF8String:argv[2]]];
        NSURL *end = [NSURL URLWithString:[NSString stringWithUTF8String:argv[3]]];
        if (![start.host isEqualToString:@"127.0.0.1"] || ![end.host isEqualToString:@"localhost"])
            return 2;
        NSBundle *office = [NSBundle bundleWithPath:
            @"/Applications/Microsoft Word 16.113.4.app/Contents/Frameworks/mso30.framework"];
        Class actual = [office load] ? NSClassFromString(@"MSAIOAuth2EmbeddedWebviewController") : Nil;
        if (!actual)
            return 2;

        Class fixture = objc_allocateClassPair(actual, "OwnedOfficeWebViewOAuthController", 0);
        if (!fixture || !class_addMethod(fixture, @selector(endWebAuthWithURL:error:),
                (IMP)ownedComplete, "v@:@@")) return 2;
        objc_registerClassPair(fixture);

        [NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 640, 480)
            styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
        [window setReleasedWhenClosed:NO];
        WKWebViewConfiguration *config = [[[NSClassFromString(@"WKWebViewConfiguration") alloc] init] autorelease];
        config.applicationNameForUserAgent = @"PomletOAuthFixture/1.0";
        config.websiteDataStore = [NSClassFromString(@"WKWebsiteDataStore") nonPersistentDataStore];
        WKWebView *view = [[NSClassFromString(@"WKWebView") alloc]
            initWithFrame:NSMakeRect(0, 0, 600, 400) configuration:config];
        OAuthRedirectFixture *delegate = [[OAuthRedirectFixture alloc] init];
        delegate->startURI = start;
        delegate->controller = ownedOAuthController(fixture, start, end, view);
        if (!delegate->controller) return 2;
        delegate->mainThread = YES;
        view.navigationDelegate = delegate;
        [window.contentView addSubview:view];
        [window orderFront:nil];

        BOOL passed = YES;
        NSArray *modes = @[NSDefaultRunLoopMode, NSModalPanelRunLoopMode,
                           NSDefaultRunLoopMode, NSModalPanelRunLoopMode];
        for (NSUInteger phase = 0; phase < modes.count; ++phase) {
            NSString *mode = [modes objectAtIndex:phase];
            BOOL fragment = phase >= 2;
            delegate->expectedCallback = [end.absoluteString stringByAppendingFormat:
                @"%scode=owned%%2Bfixture%%2Fcode%%3D&state=owned-state", fragment ? "#" : "?"];
            NSURL *authorization = fragment ? [NSURL URLWithString:
                [start.absoluteString stringByAppendingString:@"?fragment=1"]] : start;
            NSUInteger previous = delegate->matches;
            [view loadRequest:[NSURLRequest requestWithURL:authorization]];
            NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:15];
            while (delegate->matches == previous && !delegate->failed && [deadline timeIntervalSinceNow] > 0) {
                NSEvent *event = [NSApp nextEventMatchingMask:NSAnyEventMask
                    untilDate:[NSDate dateWithTimeIntervalSinceNow:.02] inMode:mode dequeue:YES];
                if (event)
                    [NSApp sendEvent:event];
                [NSApp updateWindows];
            }
            passed &= delegate->matches == previous + 1 && !delegate->failed;
        }
        printf("OAUTH WEBVIEW mockCallback=%d actualController=1 mainThread=%d policies=%lu matches=%lu\n",
            passed, delegate->mainThread, delegate->policies, delegate->matches);
        BOOL result = passed && delegate->mainThread;
        view.navigationDelegate = nil;
        [delegate->controller release];
        [completedURL release];
        completedURL = nil;
        [view removeFromSuperview];
        [view release];
        [window close];
        [window release];
        [delegate release];
        return result ? 0 : 1;
    }
}
