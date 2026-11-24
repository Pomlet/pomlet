#import <AppKit/AppKit.h>
#import <WebKit/WKWebView.h>
#import <WebKit/WKWebsiteDataStore.h>
#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#include <dlfcn.h>
#include <stdio.h>

@interface NSWindow (NavigationCapture)
- (id)platformWindow;
@end
@interface NSObject (NavigationCapture)
- (unsigned long)windowHandle;
@end

@interface WebNavigationFixture : NSObject <WKNavigationDelegate> {
@public
    NSUInteger starts, finishes, decisions, cancellations, failures;
    BOOL mainThread, requestAvailable, resized, reattached;
    BOOL loadingBegan, loadingEnded, progressFinished;
    NSUInteger progressNotifications, responses;
    BOOL responseMetadata, cancelNextResponse, cancelledError;
}
@end

@implementation WebNavigationFixture
- (id)init {
    if ((self = [super init]))
        mainThread = YES;
    return self;
}
- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
    mainThread &= [NSThread isMainThread];
    NSNumber *value = [change objectForKey:NSKeyValueChangeNewKey];
    if ([keyPath isEqualToString:@"loading"]) {
        loadingBegan |= value.boolValue;
        loadingEnded |= !value.boolValue;
    } else if ([keyPath isEqualToString:@"estimatedProgress"]) {
        ++progressNotifications;
        progressFinished |= value.doubleValue == 1;
    }
}
- (void)webView:(id)view decidePolicyForNavigationResponse:(id)response decisionHandler:(void (^)(NSInteger))handler {
    ++responses;
    id metadata = [response valueForKey:@"response"];
    responseMetadata |= [[response valueForKey:@"forMainFrame"] boolValue] &&
        [[response valueForKey:@"canShowMIMEType"] boolValue] &&
        [metadata isKindOfClass:[NSHTTPURLResponse class]] && [metadata statusCode] == 200 &&
        [[metadata MIMEType] isEqualToString:@"text/html"];
    BOOL cancel = cancelNextResponse;
    cancelNextResponse = NO;
    CFRunLoopPerformBlock(CFRunLoopGetMain(), kCFRunLoopCommonModes, ^{
        handler(cancel ? 0 : 1);
        handler(cancel ? 1 : 0); // A duplicate reply must not reverse the decision.
    });
    CFRunLoopWakeUp(CFRunLoopGetMain());
}
- (void)webView:(id)view didStartProvisionalNavigation:(id)navigation {
    starts++;
    mainThread &= [NSThread isMainThread] && navigation != nil;
}
- (void)webView:(id)view didFinishNavigation:(id)navigation {
    finishes++;
    mainThread &= [NSThread isMainThread] && navigation != nil;
}
- (void)webView:(id)view didFailProvisionalNavigation:(id)navigation withError:(NSError *)error {
    failures++;
    cancelledError |= [error.domain isEqualToString:NSURLErrorDomain] && error.code == NSURLErrorCancelled;
    printf("Web navigation error: %ld\n", (long)error.code);
    fflush(stdout);
}
- (void)webView:(id)view didFailNavigation:(id)navigation withError:(NSError *)error {
    failures++;
    cancelledError |= [error.domain isEqualToString:NSURLErrorDomain] && error.code == NSURLErrorCancelled;
    printf("Web navigation error: %ld\n", (long)error.code);
    fflush(stdout);
}
- (void)webView:(id)view decidePolicyForNavigationAction:(id)action decisionHandler:(void (^)(WKNavigationActionPolicy))handler {
    decisions++;
    mainThread &= [NSThread isMainThread];
    NSURLRequest *request = [action request];
    requestAvailable |= [request isKindOfClass:[NSURLRequest class]];
    if ([[request.URL scheme] isEqualToString:@"fixture-resized"]) {
        resized = YES;
        CFRunLoopPerformBlock(CFRunLoopGetMain(), kCFRunLoopCommonModes, ^{ handler(0); });
    } else if ([[request.URL scheme] isEqualToString:@"fixture-reattached"]) {
        reattached = YES;
        CFRunLoopPerformBlock(CFRunLoopGetMain(), kCFRunLoopCommonModes, ^{ handler(0); });
    } else if ([[request.URL scheme] isEqualToString:@"fixture-callback"]) {
        cancellations++;
        CFRunLoopPerformBlock(CFRunLoopGetMain(), kCFRunLoopCommonModes, ^{ handler(0); });
    } else {
        // WebKit's allow-without-app-link policy must not become cancellation.
        CFRunLoopPerformBlock(CFRunLoopGetMain(), kCFRunLoopCommonModes, ^{ handler((WKNavigationActionPolicy)3); });
    }
}
@end

static void pump(WebNavigationFixture *delegate, NSUInteger finishes, NSUInteger cancellations, NSString *mode) {
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:12];
    while ((delegate->finishes < finishes || delegate->cancellations < cancellations) &&
            [deadline timeIntervalSinceNow] > 0) {
        NSEvent *event = [NSApp nextEventMatchingMask:NSAnyEventMask
            untilDate:[NSDate dateWithTimeIntervalSinceNow:0.02] inMode:mode dequeue:YES];
        if (event)
            [NSApp sendEvent:event];
        [NSApp updateWindows];
    }
}

int main(int argc, char **argv) {
    @autoreleasepool {
        if ((argc < 2 || argc > 4) || !dlopen(argv[1], RTLD_NOW | RTLD_GLOBAL))
            return 2;
        [NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 640, 480)
            styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
        [window setReleasedWhenClosed:NO];
        WKWebViewConfiguration *config = [[[NSClassFromString(@"WKWebViewConfiguration") alloc] init] autorelease];
        if (argc == 4)
            config.websiteDataStore = [NSClassFromString(@"WKWebsiteDataStore") defaultDataStore];
        else
            config.websiteDataStore = [NSClassFromString(@"WKWebsiteDataStore") nonPersistentDataStore];
        WKWebView *view = [[NSClassFromString(@"WKWebView") alloc]
            initWithFrame:NSMakeRect(20, 20, 600, 400) configuration:config];
        NSView *container = [[NSView alloc] initWithFrame:window.contentView.bounds];
        WebNavigationFixture *delegate = [[WebNavigationFixture alloc] init];
        [view setNavigationDelegate:delegate];
        [view addObserver:delegate forKeyPath:@"loading" options:NSKeyValueObservingOptionNew context:NULL];
        [view addObserver:delegate forKeyPath:@"estimatedProgress" options:NSKeyValueObservingOptionNew context:NULL];
        /* A load issued before window attachment must not disappear. */
        [view loadHTMLString:@"<!doctype html><body style='margin:0;background:white'><div style='width:160px;height:80px;background:rgb(17,131,221)'></div><h1>Cocoa WebKit bridge</h1><input value='Local fixture'><script>let remembered=false;addEventListener('resize',function(){if(innerWidth===460&&innerHeight===320){remembered=true;location.href='fixture-resized://complete'};if(innerWidth===420&&innerHeight===280&&remembered)location.href='fixture-reattached://complete'})</script>" baseURL:nil];
        [window.contentView addSubview:container];
        [container addSubview:view];
        [window orderFront:nil];
        pump(delegate, 1, 0, NSDefaultRunLoopMode);
        BOOL first = delegate->finishes == 1;
        BOOL geometry = NO;
        BOOL attachment = NO;
        if (first) {
            printf("COCOA_WEBVIEW_WINDOW %lu\n", [[window platformWindow] windowHandle]);
            fflush(stdout);
            NSDate *captureDeadline = [NSDate dateWithTimeIntervalSinceNow:2.0];
            while ([captureDeadline timeIntervalSinceNow] > 0) {
                NSEvent *event = [NSApp nextEventMatchingMask:NSAnyEventMask
                    untilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]
                    inMode:NSDefaultRunLoopMode dequeue:YES];
                if (event)
                    [NSApp sendEvent:event];
                [NSApp updateWindows];
            }
            for (NSUInteger phase = 0; phase < 2; ++phase) {
                BOOL hidden = phase == 0;
                [container setHidden:hidden];
                printf("%s %lu\n", hidden ? "COCOA_HIDDEN_WINDOW" : "COCOA_UNHIDDEN_WINDOW",
                    [[window platformWindow] windowHandle]);
                fflush(stdout);
                NSDate *visibilityDeadline = [NSDate dateWithTimeIntervalSinceNow:0.5];
                while (visibilityDeadline.timeIntervalSinceNow > 0) {
                    NSEvent *event = [NSApp nextEventMatchingMask:NSAnyEventMask
                        untilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]
                        inMode:NSDefaultRunLoopMode dequeue:YES];
                    if (event) [NSApp sendEvent:event];
                    [NSApp updateWindows];
                }
            }
            [view setFrameSize:NSMakeSize(460, 320)];
            [view setFrameOrigin:NSMakePoint(30, 25)];
            NSDate *geometryDeadline = [NSDate dateWithTimeIntervalSinceNow:5];
            while (!delegate->resized && [geometryDeadline timeIntervalSinceNow] > 0) {
                NSEvent *event = [NSApp nextEventMatchingMask:NSAnyEventMask
                    untilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]
                    inMode:NSDefaultRunLoopMode dequeue:YES];
                if (event)
                    [NSApp sendEvent:event];
                [NSApp updateWindows];
            }
            geometry = delegate->resized;
            NSUInteger originalStarts = delegate->starts, originalFinishes = delegate->finishes;
            [view removeFromSuperview];
            [container removeFromSuperview];
            [window close];
            [window release];
            NSDate *detachedDeadline = [NSDate dateWithTimeIntervalSinceNow:0.2];
            while (detachedDeadline.timeIntervalSinceNow > 0) {
                NSEvent *event = [NSApp nextEventMatchingMask:NSAnyEventMask
                    untilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]
                    inMode:NSDefaultRunLoopMode dequeue:YES];
                if (event) [NSApp sendEvent:event];
            }
            window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 640, 480)
                styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
            [window setReleasedWhenClosed:NO];
            [window.contentView addSubview:view];
            [window orderFront:nil];
            [view setFrameSize:NSMakeSize(420, 280)];
            NSDate *attachmentDeadline = [NSDate dateWithTimeIntervalSinceNow:5];
            while (!delegate->reattached && attachmentDeadline.timeIntervalSinceNow > 0) {
                NSEvent *event = [NSApp nextEventMatchingMask:NSAnyEventMask
                    untilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]
                    inMode:NSDefaultRunLoopMode dequeue:YES];
                if (event) [NSApp sendEvent:event];
                [NSApp updateWindows];
            }
            attachment = delegate->reattached && delegate->starts == originalStarts &&
                delegate->finishes == originalFinishes;
            if (attachment) {
                printf("COCOA_REATTACHED_WINDOW %lu\n", [[window platformWindow] windowHandle]);
                fflush(stdout);
                NSDate *repaintDeadline = [NSDate dateWithTimeIntervalSinceNow:0.5];
                while (repaintDeadline.timeIntervalSinceNow > 0) {
                    NSEvent *event = [NSApp nextEventMatchingMask:NSAnyEventMask
                        untilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]
                        inMode:NSDefaultRunLoopMode dequeue:YES];
                    if (event) [NSApp sendEvent:event];
                    [NSApp updateWindows];
                }
            }
            [view loadHTMLString:@"<script>setTimeout(function(){location.href='fixture-callback://complete'},100)</script>" baseURL:nil];
            pump(delegate, 2, 1, NSModalPanelRunLoopMode);
            [view removeFromSuperview];
            [window.contentView addSubview:view];
            NSURL *url = [NSURL URLWithString:argc >= 3 ? [NSString stringWithUTF8String:argv[2]] : @"data:text/html,Reattached"];
            NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
            if (argc >= 3)
                [request setValue:@"cocoa-header" forHTTPHeaderField:@"X-Cocoa-Fixture"];
            [view loadRequest:request];
            pump(delegate, 3, 1, NSDefaultRunLoopMode);
        }
        BOOL navigation = first && geometry && attachment && delegate->failures == 0 && delegate->finishes >= 3 && delegate->starts >= 3 &&
            delegate->cancellations == 1 && delegate->requestAvailable && delegate->mainThread;
        BOOL responseCancel = NO;
        if (navigation && argc >= 3) {
            delegate->cancelNextResponse = YES;
            [view loadRequest:[NSURLRequest requestWithURL:[NSURL URLWithString:[NSString stringWithUTF8String:argv[2]]]]];
            NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:5];
            while (!delegate->failures && [deadline timeIntervalSinceNow] > 0) {
                NSEvent *event = [NSApp nextEventMatchingMask:NSAnyEventMask
                    untilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]
                    inMode:NSDefaultRunLoopMode dequeue:YES];
                if (event) [NSApp sendEvent:event];
                [NSApp updateWindows];
            }
            responseCancel = delegate->cancelledError && delegate->failures == 1 && delegate->finishes == 3 &&
                ![[view valueForKey:@"loading"] boolValue];
        }
        WebNavigationFixture *temporary = [[WebNavigationFixture alloc] init];
        [view setNavigationDelegate:temporary];
        [temporary release];
        BOOL weak = [view navigationDelegate] == nil;
        [view setNavigationDelegate:nil];
        BOOL progress = delegate->loadingBegan && delegate->loadingEnded && delegate->progressFinished && delegate->progressNotifications >= 2;
        BOOL response = delegate->responses > 0 && delegate->responseMetadata;
        [view removeObserver:delegate forKeyPath:@"loading"];
        [view removeObserver:delegate forKeyPath:@"estimatedProgress"];
        printf("Web navigation: first=%d navigation=%d weak=%d geometry=%d attachment=%d progress=%d response=%d responseCancel=%d failures=%lu starts=%lu finishes=%lu policies=%lu cancelled=%lu\n",
            first, navigation, weak, geometry, attachment, progress, response, responseCancel, (unsigned long)delegate->failures, (unsigned long)delegate->starts,
            (unsigned long)delegate->finishes, (unsigned long)delegate->decisions, (unsigned long)delegate->cancellations);
        fflush(stdout);
        [view removeFromSuperview];
        [view release];
        [container release];
        [delegate release];
        [window close];
        [window release];
        return navigation && weak && progress && response && responseCancel ? 0 : 1;
    }
}
