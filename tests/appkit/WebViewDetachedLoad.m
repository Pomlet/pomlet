#import <AppKit/AppKit.h>
#import <WebKit/WebKit.h>
#include <assert.h>
#include <dlfcn.h>
#include <stdio.h>

@interface DetachedLoad : NSObject <WKNavigationDelegate> {
@public
    NSWindow *window;
    NSURL *secondURL;
    NSUInteger finishes, failures, closeNotifications;
    BOOL detached, completedDetached, mainThread;
}
@end

@implementation DetachedLoad
- (id)init {
    if ((self = [super init])) mainThread = YES;
    return self;
}
- (void)windowClosed:(NSNotification *)notification {
    closeNotifications++;
}
- (void)webView:(WKWebView *)view didFinishNavigation:(WKNavigation *)navigation {
    mainThread &= [NSThread isMainThread];
    finishes++;
    if (finishes == 1) {
        [view removeFromSuperview];
        detached = view.window == nil;
        [view loadRequest:[NSURLRequest requestWithURL:secondURL]];
    } else {
        completedDetached = view.window == nil && [view.URL isEqual:secondURL] && !view.loading;
        [window.contentView addSubview:view];
    }
}
- (void)webView:(WKWebView *)view didFailNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    failures++;
}
- (void)webView:(WKWebView *)view didFailProvisionalNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    failures++;
}
@end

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
        DetachedLoad *delegate = [[DetachedLoad alloc] init];
        NSString *origin = [NSString stringWithUTF8String:argv[2]];
        delegate->secondURL = [NSURL URLWithString:[origin stringByAppendingString:@"/detached-second"]];
        delegate->window = window;
        NSUInteger windowCount = [NSApp.windows count];
        [[NSNotificationCenter defaultCenter] addObserver:delegate selector:@selector(windowClosed:)
            name:NSWindowWillCloseNotification object:nil];
        view.navigationDelegate = delegate;
        if (argc == 3) {
            [window.contentView addSubview:view];
            [window orderFront:nil];
        }
        [view loadRequest:[NSURLRequest requestWithURL:
            [NSURL URLWithString:[origin stringByAppendingString:@"/detached-first"]]]];
        NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:8];
        while (!delegate->failures && delegate->finishes < 2 && [deadline timeIntervalSinceNow] > 0) {
            NSEvent *event = [NSApp nextEventMatchingMask:NSEventMaskAny
                untilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]
                inMode:NSDefaultRunLoopMode dequeue:YES];
            if (event) [NSApp sendEvent:event];
            [NSApp updateWindows];
        }
        BOOL windowsPreserved = [NSApp.windows count] == windowCount && !delegate->closeNotifications;
        BOOL complete = windowsPreserved && delegate->detached && delegate->completedDetached && delegate->mainThread &&
            delegate->finishes == 2 && !delegate->failures && view.window == window;
        printf("DETACHED LOAD detached=%d completed=%d reattached=%d finishes=%lu failures=%lu main=%d windows=%d\n",
            delegate->detached, delegate->completedDetached, view.window == window,
            (unsigned long)delegate->finishes, (unsigned long)delegate->failures, delegate->mainThread, windowsPreserved);
        [[NSNotificationCenter defaultCenter] removeObserver:delegate];
        view.navigationDelegate = nil;
        [view removeFromSuperview];
        [view release];
        [window close];
        [window release];
        [delegate release];
        return complete ? 0 : 1;
    }
}
