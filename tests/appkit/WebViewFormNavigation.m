#import <AppKit/AppKit.h>
#import <WebKit/WebKit.h>
#include <assert.h>
#include <dlfcn.h>
#include <stdio.h>
#include <string.h>

@interface FormNavigation : NSObject <WKNavigationDelegate> {
@public
    NSUInteger finishes, failures, urlChanges;
    BOOL postSeen, postMethod, stepTwoURL, mainThread, redirects, history, historyURL;
}
@end
@implementation FormNavigation
- (id)init {
    if ((self = [super init])) mainThread = YES;
    return self;
}
- (void)observeValueForKeyPath:(NSString *)key ofObject:(id)object
                      change:(NSDictionary *)change context:(void *)context {
    assert([key isEqualToString:@"URL"]);
    urlChanges++;
    historyURL |= [[(WKWebView *)object URL].path isEqualToString:@"/step-two-history"];
    mainThread &= [NSThread isMainThread];
}
- (void)webView:(WKWebView *)view decidePolicyForNavigationAction:(WKNavigationAction *)action
    decisionHandler:(void (^)(WKNavigationActionPolicy))handler {
    mainThread &= [NSThread isMainThread];
    if ([action.request.URL.path isEqualToString:@"/step-two"]) {
        postSeen = YES;
        postMethod = [action.request.HTTPMethod isEqualToString:@"POST"];
    }
    handler(WKNavigationActionPolicyAllow);
}
- (void)webView:(WKWebView *)view didFinishNavigation:(WKNavigation *)navigation {
    mainThread &= [NSThread isMainThread];
    finishes++;
    stepTwoURL |= [view.URL.path isEqualToString:redirects ? @"/step-two-final" : @"/step-two"];
}
- (void)webView:(WKWebView *)view didFailNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    failures++;
}
- (void)webView:(WKWebView *)view didFailProvisionalNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    failures++;
}
@end

static void pump(FormNavigation *delegate) {
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:12];
    while (!delegate->failures && [deadline timeIntervalSinceNow] > 0 &&
        (!delegate->postSeen || delegate->finishes < 2 || (delegate->history && !delegate->historyURL))) {
        NSEvent *event = [NSApp nextEventMatchingMask:NSEventMaskAny
            untilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]
            inMode:NSDefaultRunLoopMode dequeue:YES];
        if (event) [NSApp sendEvent:event];
        [NSApp updateWindows];
    }
}

int main(int argc, char **argv) {
    @autoreleasepool {
        assert((argc == 3 || argc == 4) && dlopen(argv[1], RTLD_NOW | RTLD_GLOBAL));
        [NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 640, 480)
            styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
        [window setReleasedWhenClosed:NO];
        WKWebViewConfiguration *configuration = [[[NSClassFromString(@"WKWebViewConfiguration") alloc] init] autorelease];
        WKWebView *view = [[NSClassFromString(@"WKWebView") alloc]
            initWithFrame:NSMakeRect(20, 20, 600, 400) configuration:configuration];
        FormNavigation *delegate = [[FormNavigation alloc] init];
        delegate->redirects = argc == 4 && strcmp(argv[3], "redirect") == 0;
        delegate->history = argc == 4 && strcmp(argv[3], "history") == 0;
        view.navigationDelegate = delegate;
        [view addObserver:delegate forKeyPath:@"URL" options:0 context:NULL];
        [window.contentView addSubview:view];
        [window orderFront:nil];
        NSString *origin = [NSString stringWithUTF8String:argv[2]];
        NSURL *firstURL = [NSURL URLWithString:[origin stringByAppendingString:@"/step-one"]];
        [view loadRequest:[NSURLRequest requestWithURL:firstURL]];
        pump(delegate);
        BOOL complete = delegate->finishes == 2 && delegate->postSeen && delegate->postMethod &&
            delegate->stepTwoURL && (!delegate->history || delegate->historyURL) &&
            delegate->urlChanges > 0 && delegate->mainThread && !delegate->failures;
        printf("FORM NAVIGATION post=%d method=%d finalURL=%d urlChanges=%lu finishes=%lu failures=%lu main=%d history=%d\n",
            delegate->postSeen, delegate->postMethod, delegate->stepTwoURL,
            (unsigned long)delegate->urlChanges, (unsigned long)delegate->finishes,
            (unsigned long)delegate->failures, delegate->mainThread, delegate->historyURL);
        [view removeObserver:delegate forKeyPath:@"URL"];
        view.navigationDelegate = nil;
        [view removeFromSuperview];
        [view release];
        [window close];
        [window release];
        [delegate release];
        return complete ? 0 : 1;
    }
}
