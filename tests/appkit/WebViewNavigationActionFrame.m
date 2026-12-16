// A navigation action names the frame it targets and the one that started it: a main-frame
// navigation of a web view targets that web view's main frame with the action's request.
#import <AppKit/AppKit.h>
#import <WebKit/WebKit.h>
#include <dlfcn.h>
#include <stdio.h>

@interface ActionFrameDelegate : NSObject <WKNavigationDelegate> {
@public
    WKWebView *view;
    BOOL decided, mainFrame, sameView, sameRequest, sourceFrame, plainClick, noDownload;
}
@end

@implementation ActionFrameDelegate
- (void)webView:(WKWebView *)webView decidePolicyForNavigationAction:(WKNavigationAction *)action
    decisionHandler:(void (^)(WKNavigationActionPolicy))handler {
    if (![[action.request.URL scheme] isEqualToString:@"fixture-frame"]) {
        handler(WKNavigationActionPolicyAllow);
        return;
    }

    WKFrameInfo *target = action.targetFrame;
    decided = YES;
    mainFrame = target.isMainFrame;
    sameView = target.webView == view;
    sameRequest = [target.request.URL isEqual:action.request.URL];
    sourceFrame = action.sourceFrame != nil;
    plainClick = action.buttonNumber == 0;
    noDownload = !action.shouldPerformDownload;
    handler(WKNavigationActionPolicyCancel);
}
@end

int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc != 2 || !dlopen(argv[1], RTLD_NOW | RTLD_GLOBAL))
            return 2;

        [NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 320, 240)
            styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
        WKWebViewConfiguration *config = [[[NSClassFromString(@"WKWebViewConfiguration") alloc] init] autorelease];
        WKWebView *view = [[NSClassFromString(@"WKWebView") alloc] initWithFrame:window.contentView.bounds configuration:config];
        ActionFrameDelegate *delegate = [[ActionFrameDelegate alloc] init];
        delegate->view = view;
        view.navigationDelegate = delegate;
        [window.contentView addSubview:view];
        [window orderFront:nil];
        [view loadHTMLString:@"<script>location.href='fixture-frame://target'</script>" baseURL:nil];

        NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:12];
        while (!delegate->decided && [deadline timeIntervalSinceNow] > 0) {
            NSEvent *event = [NSApp nextEventMatchingMask:NSAnyEventMask
                untilDate:[NSDate dateWithTimeIntervalSinceNow:0.02] inMode:NSDefaultRunLoopMode dequeue:YES];
            if (event)
                [NSApp sendEvent:event];
        }

        printf("Navigation action frame: decided=%d mainFrame=%d sameView=%d sameRequest=%d source=%d plainClick=%d noDownload=%d\n",
            delegate->decided, delegate->mainFrame, delegate->sameView, delegate->sameRequest,
            delegate->sourceFrame, delegate->plainClick, delegate->noDownload);
        return delegate->decided && delegate->mainFrame && delegate->sameView && delegate->sameRequest &&
            delegate->sourceFrame && delegate->plainClick && delegate->noDownload ? 0 : 1;
    }
}
