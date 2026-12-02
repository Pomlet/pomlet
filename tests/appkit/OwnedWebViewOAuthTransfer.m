#import <AppKit/AppKit.h>
#import <WebKit/WebKit.h>
#import "OfficeOAuthOwned.h"
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
#include <string.h>

@interface NSObject (OwnedOAuthTransferAPI)
+ (void)sharedStartup;
+ (id)getDefault;
- (void)setClientId:(NSString *)client;
- (void)setRedirectUri:(NSString *)redirect;
- (void)setBackgroundThreadPoolLimit:(int)limit;
+ (id)createComponentsWithConfiguration:(id)configuration storageManager:(id)storage;
- (id)getStorageManager;
+ (id)startup:(id)configuration platformComponents:(id)components flights:(NSDictionary *)flights;
+ (void)shutdown;
- (id)initWithUxContext:(id)context telemetry:(id)telemetry configuration:(id)configuration hideWebview:(BOOL)hide;
- (BOOL)loadView:(NSError **)error;
- (WKWebView *)webView;
- (void)setNavigationEventSink:(id)sink;
- (void)transferToMsal;
- (void)loadUrl:(NSURL *)url headers:(id)headers;
+ (id)getEmbeddedBrowserFactory;
- (id)createEmbeddedBrowser:(id)parameters telemetry:(id)telemetry;
- (id)getValue;
- (id)getError;
- (int)getStatus;
- (unsigned)getTag;
- (long long)getErrorCode;
- (void)runWebFlow:(NSURL *)start endUri:(NSURL *)end headers:(id)headers
    eventSink:(id)sink isBrowserSsoEnabled:(BOOL)sso;
@end

// No real cache object is constructed. Unknown storage methods terminate before
// arguments can be inspected or any fallback implementation can execute.
@interface TransferOwnedStorage : NSObject
@end
@implementation TransferOwnedStorage
- (BOOL)isCodeSigned { return NO; }
- (NSString *)getTelemetryPrefix { return @"owned-fixture"; }
- (BOOL)isSingleFamilyRefreshTokenEnabled { return NO; }
- (NSMethodSignature *)methodSignatureForSelector:(SEL)selector {
    NSMethodSignature *signature = [super methodSignatureForSelector:selector];
    if (!signature) {
        fprintf(stderr, "OWNED STORAGE forbiddenSelector=%s count=1\n", sel_getName(selector));
        fflush(stderr);
        _Exit(90);
    }
    return signature;
}
@end

@interface TransferHostContext : NSObject
@property(nonatomic, retain) NSViewController *viewController;
@end
@implementation TransferHostContext
@synthesize viewController;
- (NSRect)frame { return viewController.view.frame; }
- (void)dealloc { [viewController release]; [super dealloc]; }
@end

@interface TransferSink : NSObject {
@public
    BOOL awaitingTransfer, transferred, transferError;
    NSUInteger navigated;
    id transferFailure;
    id hosted;
    NSString *navigationTrigger;
    BOOL hostedAtTrigger;
}
@end
@implementation TransferSink
- (BOOL)onNavigating:(NSString *)target {
    if (navigationTrigger && [target isEqualToString:navigationTrigger]) {
        hostedAtTrigger = [[hosted webView] navigationDelegate] == hosted;
        awaitingTransfer = YES;
        [hosted transferToMsal];
        return NO;
    }
    return YES;
}
- (void)onNavigated:(NSString *)target error:(id)error {
    ++navigated;
    if (awaitingTransfer && (!navigationTrigger || !target.length)) {
        transferred = YES;
        transferError = error != nil;
        transferFailure = [error retain];
    }
}
- (void)dealloc { [transferFailure release]; [super dealloc]; }
@end

@interface TransferResultSink : NSObject {
@public
    NSUInteger completed;
    BOOL success, mainThread;
}
@end
@implementation TransferResultSink
- (void)onComplete:(id)result {
    ++completed;
    printf("OAUTH TRANSFER applicationCompletion=1\n");
    success = result && [result getError] == nil;
    mainThread = [NSThread isMainThread];
}
@end

@interface TransferPolicyAdapter : NSObject <WKNavigationDelegate> {
@public
    NSURL *start;
    id controller;
    NSUInteger policies;
    BOOL failed;
}
@end
@implementation TransferPolicyAdapter
- (void)webView:(WKWebView *)view decidePolicyForNavigationAction:(WKNavigationAction *)action
    decisionHandler:(void (^)(WKNavigationActionPolicy))handler {
    ++policies;
    NSURL *url = action.request.URL;
    BOOL ordinary = [url.scheme isEqualToString:@"http"] &&
        [url.host isEqualToString:start.host] && [url.port isEqual:start.port] &&
        ([url.path isEqualToString:@"/authorize"] || [url.path isEqualToString:@"/login"]);
    [controller webView:view decidePolicyForNavigationAction:action decisionHandler:^(NSInteger policy) {
        handler(ordinary ? WKNavigationActionPolicyAllow : policy);
    }];
}
- (void)webView:(WKWebView *)view didFailProvisionalNavigation:(WKNavigation *)navigation
    withError:(NSError *)error {
    failed |= ![error.domain isEqualToString:NSURLErrorDomain] || error.code != NSURLErrorCancelled;
}
@end

static void pump(void) {
    NSEvent *event = [NSApp nextEventMatchingMask:NSAnyEventMask
        untilDate:[NSDate dateWithTimeIntervalSinceNow:.02] inMode:NSDefaultRunLoopMode dequeue:YES];
    if (event)
        [NSApp sendEvent:event];
    [NSApp updateWindows];
}

int main(int argc, char **argv) {
    setvbuf(stdout, NULL, _IOLBF, 0);
    @autoreleasepool {
        BOOL navigationTransfer = argc == 5 && !strcmp(argv[4], "owned-navigation-transfer");
        if ((argc != 4 && !navigationTransfer) || !dlopen(argv[1], RTLD_NOW | RTLD_GLOBAL)) return 2;
        NSURL *start = [NSURL URLWithString:[NSString stringWithUTF8String:argv[2]]];
        NSURL *end = [NSURL URLWithString:[NSString stringWithUTF8String:argv[3]]];
        if (![start.host isEqualToString:@"127.0.0.1"] || ![end.host isEqualToString:@"localhost"])
            return 2;
        NSBundle *office = [NSBundle bundleWithPath:
            @"/Applications/Microsoft Word 16.113.4.app/Contents/Frameworks/mso30.framework"];
        Class hostedClass = [office load] ? NSClassFromString(@"MSAIBasicHostedWebViewUIController") : Nil;
        if (!hostedClass) return 2;

        Class msal = NSClassFromString(@"MSALInternal");
        Class registry = NSClassFromString(@"MSAIAuthenticatorFactoryInternal");
        [msal sharedStartup];
        id configuration = [NSClassFromString(@"MSAIAuthConfigurationInternal") getDefault];
        [configuration setClientId:@"owned-fixture-client"];
        [configuration setRedirectUri:@"http://localhost/owned-fixture-callback"];
        [configuration setBackgroundThreadPoolLimit:2];
        id storage = [[[TransferOwnedStorage alloc] init] autorelease];
        id response = [msal createComponentsWithConfiguration:configuration storageManager:storage];
        if (!response || [response getError]) {
            printf("OAUTH TRANSFER bootstrapComponents=0\n");
            return 9;
        }
        id components = [response getValue];
        BOOL preserved = [components getStorageManager] == storage;
        printf("OAUTH TRANSFER storagePreserved=%d\n", preserved);
        if (!preserved) return 10;
        id startupError = nil;
        @try {
            startupError = [registry startup:configuration platformComponents:components flights:@{}];
        } @catch (NSException *exception) {
            printf("OAUTH TRANSFER bootstrapException=1 class=%s\n", object_getClassName(exception));
            return 12;
        }
        if (startupError) {
            printf("OAUTH TRANSFER bootstrap=0 status=%d tag=%u code=%lld\n",
                [startupError getStatus], [startupError getTag], [startupError getErrorCode]);
            return 11;
        }
        printf("OAUTH TRANSFER bootstrap=1\n");
        @try {
            [NSApplication sharedApplication];
            NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 640, 480)
                styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
            window.releasedWhenClosed = NO;
            NSViewController *host = [[[NSViewController alloc] initWithNibName:nil bundle:nil] autorelease];
            host.view = window.contentView;
            TransferHostContext *context = [[[TransferHostContext alloc] init] autorelease];
            context.viewController = host;
            id telemetry = [[[OwnedTelemetry alloc] init] autorelease];
            id hosted = [[hostedClass alloc] initWithUxContext:context telemetry:telemetry
                configuration:[[[OwnedHostedConfiguration alloc] init] autorelease] hideWebview:NO];
            if (!hosted || ![hosted loadView:NULL]) return 3;
            WKWebView *view = [[hosted webView] retain];
            if (![view isKindOfClass:NSClassFromString(@"WKWebView")]) return 4;
            TransferSink *sink = [[[TransferSink alloc] init] autorelease];
            [hosted setNavigationEventSink:sink];
            if (navigationTransfer) {
                sink->hosted = hosted;
                sink->navigationTrigger = @"oneauth:owned-transfer";
            }
            [window orderFront:nil];

            // Seed only this disposable store before invoking Office's real clear.
            NSURL *seed = [NSURL URLWithString:[NSString stringWithFormat:
                @"http://127.0.0.1:%@/seed%@", start.port, navigationTransfer ? @"?transfer=1" : @""]];
            [hosted loadUrl:seed headers:[[[OwnedHeaders alloc] init] autorelease]];
            BOOL initialDelegate = NO;
            NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:10];
            while ((navigationTransfer ? !sink->transferred : (!sink->navigated || view.loading)) &&
                    [deadline timeIntervalSinceNow] > 0)
                pump();
            initialDelegate = navigationTransfer ? sink->hostedAtTrigger : view.navigationDelegate == hosted;
            if (!navigationTransfer && (!sink->navigated || view.loading)) {
                printf("OAUTH TRANSFER seedNavigated=%lu loading=%d initialDelegate=%d delegatePresent=%d\n",
                    sink->navigated, view.loading, initialDelegate, view.navigationDelegate != nil);
                return 5;
            }

            if (!navigationTransfer) {
                sink->awaitingTransfer = YES;
                [hosted transferToMsal];
            }
            deadline = [NSDate dateWithTimeIntervalSinceNow:10];
            while (!sink->transferred && [deadline timeIntervalSinceNow] > 0)
                pump();
            if (!sink->transferred || sink->transferError) {
                printf("OAUTH TRANSFER transferred=%d error=%d status=%d tag=%u code=%lld\n",
                    sink->transferred, sink->transferError, [sink->transferFailure getStatus],
                    [sink->transferFailure getTag], [sink->transferFailure getErrorCode]);
                return 6;
            }
            sink->awaitingTransfer = NO;
            printf("OAUTH TRANSFER transferred=1\n");
            if (getenv("POMLET_OWNED_TRANSFER_BOOTSTRAP_ONLY")) {
                [hosted setNavigationEventSink:nil];
                [hosted release];
                [view release];
                [window close];
                [window release];
                return 0;
            }

            // Use the factory installed by MSALInternal.setEmbeddedBrowserOverride:,
            // rather than constructing another browser or bypassing the handoff.
            id factory = [NSClassFromString(@"MSAIAuthenticatorFactoryInternal") getEmbeddedBrowserFactory];
            // Completion reads the native backing of this parameter object.
            // A selector-compatible stand-in is insufficient at that boundary.
            id parameters = [NSClassFromString(@"MSAIAuthParametersInternal") getDefault];
            [parameters setClientId:@"owned-fixture-client"];
            [parameters setRedirectUri:@"http://localhost/owned-fixture-callback"];
            id factoryResult = [factory createEmbeddedBrowser:parameters telemetry:telemetry];
            id browser = [[factoryResult getValue] retain];
            if (!browser || [factoryResult getError]) return 7;
            printf("OAUTH TRANSFER factoryBrowser=1\n");
            TransferResultSink *result = [[[TransferResultSink alloc] init] autorelease];
            if (getenv("POMLET_OWNED_TRANSFER_PAUSE")) {
                printf("OAUTH TRANSFER beforeFlowPause=45 pid=%d\n", getpid());
                sleep(45);
            }
            [browser runWebFlow:start endUri:end headers:[[[OwnedHeaders alloc] init] autorelease]
                eventSink:result isBrowserSsoEnabled:NO];
            id controller = [view.navigationDelegate retain];
            BOOL reassigned = controller && controller != hosted &&
                [controller isKindOfClass:NSClassFromString(@"MSAIOAuth2EmbeddedWebviewController")] &&
                [controller webView] == view;
            if (!reassigned) return 8;
            TransferPolicyAdapter *adapter = [[[TransferPolicyAdapter alloc] init] autorelease];
            adapter->start = start;
            adapter->controller = controller;
            view.navigationDelegate = adapter;
            printf("OAUTH TRANSFER reassigned=%d\n", reassigned);

            deadline = [NSDate dateWithTimeIntervalSinceNow:15];
            while (!result->completed && !adapter->failed && [deadline timeIntervalSinceNow] > 0)
                pump();
            for (unsigned i = 0; i < 10; ++i)
                pump();
            BOOL completed = result->completed == 1 && result->success && !adapter->failed;
            BOOL closed = ![[controller window] isVisible];
            printf("OAUTH TRANSFER initialDelegate=%d transferred=1 reassigned=%d completed=%d mainThread=%d windowClosed=%d policies=%lu\n",
                initialDelegate, reassigned, completed, result->mainThread, closed, adapter->policies);

            view.navigationDelegate = nil;
            [hosted setNavigationEventSink:nil];
            [controller release];
            [browser release];
            [hosted release];
            [view release];
            [window close];
            [window release];
            return initialDelegate && completed && result->mainThread && closed ? 0 : 1;
        } @catch (NSException *exception) {
            printf("OAUTH TRANSFER flowException=1 class=%s\n", object_getClassName(exception));
            return 13;
        } @finally {
            [registry shutdown];
            printf("OAUTH TRANSFER shutdown=1\n");
        }
    }
}
