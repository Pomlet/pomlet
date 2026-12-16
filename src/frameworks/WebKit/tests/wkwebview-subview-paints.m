// Copyright (C) 2026 Lubos Dolezel
#import <AppKit/AppKit.h>
#import <WebKit/WebKit.h>

// A WKWebView shows its page wherever it sits in the view hierarchy: here as a subview of an
// opaque view that fills itself, the way a custom container draws its background. The page is
// solid red; the view's display (cacheDisplayInRect:toBitmapImageRep:) must show it.
// usage: wkwebview-subview-paints [SECONDS [HOLD]]: wait up to SECONDS for the page (default 20),
// then keep the window on screen for HOLD seconds
// Needs the native web view helper (DARLING_WEBVIEW_SOCKET) and a display.

@interface FilledView : NSView
@end

@implementation FilledView
- (BOOL)isOpaque
{
    return YES;
}

- (BOOL)isFlipped
{
    return YES;
}

- (void)drawRect:(NSRect)rect
{
    [[NSColor blueColor] set];
    NSRectFill(rect);
}
@end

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

static BOOL centerIsRed(NSView *view)
{
    NSBitmapImageRep *bitmap = [view bitmapImageRepForCachingDisplayInRect:[view bounds]];
    [view cacheDisplayInRect:[view bounds] toBitmapImageRep:bitmap];
    NSColor *color = [[bitmap colorAtX:[bitmap pixelsWide] / 2 y:[bitmap pixelsHigh] / 2]
        colorUsingColorSpace:[NSColorSpace deviceRGBColorSpace]];
    return [color redComponent] > 0.8 && [color greenComponent] < 0.2 && [color blueComponent] < 0.2;
}

int main(int argc, char **argv)
{
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSTimeInterval seconds = argc > 1 ? atof(argv[1]) : 20;
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(100, 100, 400, 300)
            styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
        FilledView *container = [[FilledView alloc] initWithFrame:NSMakeRect(0, 0, 400, 300)];
        NSView *inner = [[NSView alloc] initWithFrame:NSMakeRect(20, 20, 360, 260)];
        WKWebView *webView = [[WKWebView alloc] initWithFrame:[inner bounds]
            configuration:[[WKWebViewConfiguration alloc] init]];
        LoadDelegate *delegate = [[LoadDelegate alloc] init];
        webView.navigationDelegate = delegate;
        [inner addSubview:webView];
        [container addSubview:inner];
        [window setContentView:container];
        [window makeKeyAndOrderFront:nil];
        [webView loadHTMLString:@"<html><body style='margin:0;background:#f00'></body></html>" baseURL:nil];

        NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:seconds];
        BOOL red = NO;
        while (!red && deadline.timeIntervalSinceNow > 0) {
            [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.2]];
            NSEvent *event;
            while ((event = [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:nil inMode:NSDefaultRunLoopMode dequeue:YES]))
                [NSApp sendEvent:event];
            red = delegate->loaded && centerIsRed(webView);
        }
        printf("loaded %d red %d\n", delegate->loaded, red);
        fflush(stdout);
        if (argc > 2)
            [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:atof(argv[2])]];
        printf(red ? "PASS\n" : "FAILED\n");
        return !red;
    }
}
