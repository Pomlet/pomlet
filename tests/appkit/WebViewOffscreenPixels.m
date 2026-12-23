// A WKWebView in a window draws its page: the view's rendering shows the page's colours, not
// black. Pages the native helper renders offscreen (Wayland) reach the view as frames, so this
// covers the helper's whole frame path, including how WebKit hands frames to its stage.
// Run with DARLING_WEBVIEW_SOCKET and a Wayland display. Prints PASS or FAIL.
#import <AppKit/AppKit.h>
#import <WebKit/WebKit.h>
#include <stdio.h>
#include <stdlib.h>

@interface PixelProbe : NSObject <WKNavigationDelegate> {
@public
    WKWebView *view;
    BOOL finished;
    NSError *failure;
}
@end

@implementation PixelProbe
- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation {
    finished = YES;
}
- (void)webView:(WKWebView *)webView didFailNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    failure = [error retain];
}
- (void)webView:(WKWebView *)webView didFailProvisionalNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    failure = [error retain];
}

// The colour the view draws at a point in its own top-left coordinates, as 8-bit RGB.
- (BOOL)colourAt:(NSPoint)point is:(const NSUInteger *)expected {
    NSBitmapImageRep *rep = [view bitmapImageRepForCachingDisplayInRect:[view bounds]];
    [view cacheDisplayInRect:[view bounds] toBitmapImageRep:rep];
    NSUInteger pixel[4] = {0};
    [rep getPixel:pixel atX:(NSInteger)point.x y:(NSInteger)point.y];
    for (int i = 0; i < 3; i++)
        if (pixel[i] + 8 < expected[i] || pixel[i] > expected[i] + 8)
            return NO;
    return YES;
}
@end

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(100, 100, 320, 240)
            styleMask:NSTitledWindowMask backing:NSBackingStoreBuffered defer:NO];
        PixelProbe *probe = [PixelProbe new];
        probe->view = [[WKWebView alloc] initWithFrame:[[window contentView] bounds]
            configuration:[WKWebViewConfiguration new]];
        probe->view.navigationDelegate = probe;
        [[window contentView] addSubview:probe->view];
        [window orderFront:nil];
        [probe->view loadHTMLString:@"<!doctype html><body style='margin:0;background:rgb(200,30,40)'>"
            "<div style='width:60px;height:60px;background:rgb(20,160,90)'></div>" baseURL:nil];

        static const NSUInteger page[] = {200, 30, 40}, marker[] = {20, 160, 90};
        BOOL drawn = NO;
        NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:20];
        while (!drawn && !probe->failure && [deadline timeIntervalSinceNow] > 0) {
            [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
                beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.25]];
            drawn = probe->finished && [probe colourAt:NSMakePoint(30, 30) is:marker] &&
                [probe colourAt:NSMakePoint(200, 150) is:page];
        }
        if (!drawn) {
            printf("FAIL: the view never drew the page (finished %d, error %s %ld)\n", probe->finished,
                probe->failure ? [[probe->failure domain] UTF8String] : "none", (long)[probe->failure code]);
            return 1;
        }
        printf("PASS: the view draws the page's colours\n");
    }
    return 0;
}
