#import <AppKit/AppKit.h>
#import <WebKit/WebKit.h>
#import "OfficeOAuthOwned.h"
#include <dlfcn.h>
#include <stdio.h>
#include <string.h>

@interface NSObject (OwnedOAuthLifecycleAPI)
- (void)startWithCompletionHandler:(void (^)(NSURL *, NSError *))handler;
- (WKWebView *)webView;
@end

@interface OAuthLifecycleAdapter : NSObject <WKNavigationDelegate> {
@public
    NSURL *startURI;
    id controller;
    NSUInteger policies;
    BOOL failed;
}
@end

@implementation OAuthLifecycleAdapter
- (void)webView:(WKWebView *)view decidePolicyForNavigationAction:(WKNavigationAction *)action
    decisionHandler:(void (^)(WKNavigationActionPolicy))handler {
    ++policies;
    NSURL *url = action.request.URL;
    // Only the two known cleartext fixture pages bypass Office's HTTP policy.
    // Callback classification, real completion, window close and cancellation
    // execute unmodified Office code.
    BOOL ordinaryFixture = [url.scheme isEqualToString:@"http"] &&
        [url.host isEqualToString:startURI.host] && [url.port isEqual:startURI.port] &&
        ([url.path isEqualToString:@"/authorize"] || [url.path isEqualToString:@"/login"]);
    [controller webView:view decidePolicyForNavigationAction:action decisionHandler:^(NSInteger policy) {
        handler(ordinaryFixture ? WKNavigationActionPolicyAllow : policy);
    }];
}
- (void)webView:(WKWebView *)view didFailProvisionalNavigation:(WKNavigation *)navigation
    withError:(NSError *)error {
    failed |= ![error.domain isEqualToString:NSURLErrorDomain] || error.code != NSURLErrorCancelled;
}
@end

static void pump(NSString *mode) {
    NSEvent *event = [NSApp nextEventMatchingMask:NSAnyEventMask
        untilDate:[NSDate dateWithTimeIntervalSinceNow:.02] inMode:mode dequeue:YES];
    if (event)
        [NSApp sendEvent:event];
    [NSApp updateWindows];
}

int main(int argc, char **argv) {
    @autoreleasepool {
        BOOL drainFallback = argc == 5 && strcmp(argv[4], "owned-fallback-drain") == 0;
        if ((argc != 4 && !drainFallback) || !dlopen(argv[1], RTLD_NOW | RTLD_GLOBAL))
            return 2;
        NSURL *start = [NSURL URLWithString:[NSString stringWithUTF8String:argv[2]]];
        NSURL *end = [NSURL URLWithString:[NSString stringWithUTF8String:argv[3]]];
        BOOL ownedHTTP = [end.scheme isEqualToString:@"http"] && [end.host isEqualToString:@"localhost"];
        BOOL ownedCustom = end.scheme && [end.scheme caseInsensitiveCompare:@"msauth.com.microsoft.Word"] == NSOrderedSame &&
            [end.host isEqualToString:@"auth"];
        if (![start.host isEqualToString:@"127.0.0.1"] || (!ownedHTTP && !ownedCustom))
            return 2;
        NSBundle *office = [NSBundle bundleWithPath:
            @"/Applications/Microsoft Word 16.113.4.app/Contents/Frameworks/mso30.framework"];
        Class actual = [office load] ? NSClassFromString(@"MSAIOAuth2EmbeddedWebviewController") : Nil;
        if (!actual)
            return 2;

        [NSApplication sharedApplication];
        BOOL passed = YES, mainThread = YES, closedBeforeCompletion = YES, modalStopped = NO;
        NSUInteger totalPolicies = 0, totalCompletions = 0;
        for (NSString *mode in @[NSDefaultRunLoopMode, NSModalPanelRunLoopMode, @"OwnedModalSession"]) {
            BOOL realModal = [mode isEqualToString:@"OwnedModalSession"];
            NSString *runMode = realModal ? NSModalPanelRunLoopMode : mode;
            WKWebViewConfiguration *config = [[[NSClassFromString(@"WKWebViewConfiguration") alloc] init] autorelease];
            config.websiteDataStore = [NSClassFromString(@"WKWebsiteDataStore") nonPersistentDataStore];
            config.applicationNameForUserAgent = @"PomletOAuthFixture/1.0";
            WKWebView *view = [[NSClassFromString(@"WKWebView") alloc]
                initWithFrame:NSMakeRect(0, 0, 580, 672) configuration:config];
            id controller = ownedOAuthController(actual, start, end, view);
            if (!controller) return 3;

            __block NSUInteger completions = 0;
            __block BOOL correctURL = NO, completedOnMain = NO, closed = NO;
            NSString *expected = [end.absoluteString stringByAppendingString:
                @"?code=owned%2Bfixture%2Fcode%3D&state=owned-state"];
            [controller startWithCompletionHandler:^(NSURL *callback, NSError *error) {
                ++completions;
                NSString *actualString = callback.absoluteString;
                NSRange actualColon = [actualString rangeOfString:@":"];
                NSRange expectedColon = [expected rangeOfString:@":"];
                correctURL = !error && actualString && callback.scheme && actualColon.location != NSNotFound &&
                    [callback.scheme caseInsensitiveCompare:end.scheme] == NSOrderedSame &&
                    [[actualString substringFromIndex:actualColon.location + 1]
                        isEqualToString:[expected substringFromIndex:expectedColon.location + 1]];
                completedOnMain = [NSThread isMainThread];
                closed = ![[controller window] isVisible];
                if (realModal)
                    [NSApp stopModalWithCode:NSModalResponseOK];
            }];
            if ([controller webView] != view) return 4;

            OAuthLifecycleAdapter *adapter = [[OAuthLifecycleAdapter alloc] init];
            adapter->controller = controller;
            adapter->startURI = start;
            view.navigationDelegate = adapter;

            NSModalSession session = realModal ? [NSApp beginModalSessionForWindow:[controller window]] : NULL;
            NSModalResponse modalResult = NSModalResponseContinue;

            NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:15];
            while (completions == 0 && !adapter->failed && [deadline timeIntervalSinceNow] > 0) {
                if (session) {
                    modalResult = [NSApp runModalSession:session];
                    [[NSRunLoop currentRunLoop] runMode:runMode
                        beforeDate:[NSDate dateWithTimeIntervalSinceNow:.02]];
                } else {
                    pump(runMode);
                }
            }
            if (session) {
                modalResult = [NSApp runModalSession:session];
                [NSApp endModalSession:session];
                modalStopped = modalResult == NSModalResponseOK && [NSApp modalWindow] == nil;
            }
            // Give cancellation/windowWillClose callbacks time to expose duplicates.
            for (unsigned i = 0; i < 10; ++i)
                pump(runMode);
            passed &= completions == 1 && correctURL && !adapter->failed;
            mainThread &= completedOnMain;
            closedBeforeCompletion &= closed;
            totalPolicies += adapter->policies;
            totalCompletions += completions;

            view.navigationDelegate = nil;
            [controller release];
            [view release];
            [adapter release];
        }
        if (drainFallback) {
            // The owned intermediate page schedules a fallback after three
            // seconds. Keep the process/engine alive beyond that deadline so
            // the runner can detect any late request from a leaked view.
            NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:3.3];
            while ([deadline timeIntervalSinceNow] > 0)
                pump(NSDefaultRunLoopMode);
        }
        printf("OAUTH LIFECYCLE complete=%d mainThread=%d windowClosed=%d modalStopped=%d policies=%lu completions=%lu\n",
            passed, mainThread, closedBeforeCompletion, modalStopped, totalPolicies, totalCompletions);
        return passed && mainThread && closedBeforeCompletion && modalStopped ? 0 : 1;
    }
}
