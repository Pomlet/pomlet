// Copyright (C) 2026 Lubos Dolezel
#import <AppKit/AppKit.h>
#import <WebKit/WebKit.h>

// A WKWebView's page lays out at the view's size: after the view's frame is set many times to the
// size it already has, then to a new width and back, the page follows each change. The page is red
// when wider than 320 pixels and blue otherwise (a CSS width media query); the view's display
// (cacheDisplayInRect:toBitmapImageRep:) shows which.
// usage: wkwebview-resize [SECONDS]: wait up to SECONDS for the page and for each size (default 20)
// Needs the native web view helper (DARLING_WEBVIEW_SOCKET) and a display.

@interface LoadDelegate : NSObject <WKNavigationDelegate> {
@public
    BOOL loaded;
}
@end

@implementation LoadDelegate
- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation
{
    loaded = YES;
}
@end

static NSTimeInterval seconds;
static int failures;

static void spinUntil(BOOL (^done)(void))
{
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while (!done() && deadline.timeIntervalSinceNow > 0) {
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
        NSEvent *event;
        while ((event = [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:nil inMode:NSDefaultRunLoopMode dequeue:YES]))
            [NSApp sendEvent:event];
    }
}

static NSString *centerColour(NSView *view)
{
    NSBitmapImageRep *bitmap = [view bitmapImageRepForCachingDisplayInRect:[view bounds]];
    [view cacheDisplayInRect:[view bounds] toBitmapImageRep:bitmap];
    NSColor *color = [[bitmap colorAtX:[bitmap pixelsWide] / 2 y:[bitmap pixelsHigh] / 2]
        colorUsingColorSpace:[NSColorSpace deviceRGBColorSpace]];
    if ([color redComponent] > 0.8 && [color greenComponent] < 0.2 && [color blueComponent] < 0.2)
        return @"red";
    if ([color redComponent] < 0.2 && [color greenComponent] < 0.2 && [color blueComponent] > 0.8)
        return @"blue";
    return [color description];
}

static void expectColour(WKWebView *webView, NSString *expected, const char *name)
{
    __block NSString *seen = nil;
    spinUntil(^BOOL {
        seen = centerColour(webView);
        return [seen isEqual:expected];
    });
    printf("%s: %s (%s, expected %s)\n", [seen isEqual:expected] ? "PASS" : "FAIL", name, [seen UTF8String],
        [expected UTF8String]);
    if (![seen isEqual:expected])
        failures++;
}

int main(int argc, char **argv)
{
    @autoreleasepool {
        [NSApplication sharedApplication];
        seconds = argc > 1 ? atof(argv[1]) : 20;
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(100, 100, 400, 300)
            styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
        NSView *container = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 400, 300)];
        WKWebView *webView = [[WKWebView alloc] initWithFrame:NSMakeRect(0, 0, 360, 260)
            configuration:[[WKWebViewConfiguration alloc] init]];
        LoadDelegate *delegate = [[LoadDelegate alloc] init];
        webView.navigationDelegate = delegate;
        [container addSubview:webView];
        [window setContentView:container];
        [window makeKeyAndOrderFront:nil];
        [webView loadHTMLString:@"<html><style>body{margin:0;background:#f00}"
            "@media (max-width:320px){body{background:#00f}}</style><body></body></html>" baseURL:nil];
        spinUntil(^BOOL { return delegate->loaded; });
        expectColour(webView, @"red", "initial width 360");

        for (int i = 0; i < 50; i++)
            [webView setFrame:NSMakeRect(0, 0, 360, 260)];
        expectColour(webView, @"red", "unchanged frame set repeatedly");

        [webView setFrameSize:NSMakeSize(300, 260)];
        expectColour(webView, @"blue", "narrower, 300");

        [webView setFrame:NSMakeRect(10, 10, 360, 260)];
        expectColour(webView, @"red", "back to 360");
    }
    printf(failures ? "FAILED\n" : "OK\n");
    return failures != 0;
}
