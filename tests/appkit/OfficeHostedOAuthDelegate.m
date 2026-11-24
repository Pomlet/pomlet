#import <AppKit/AppKit.h>
#import <Foundation/Foundation.h>
#import "OfficeOAuthOwned.h"
#include <stdio.h>
#include <unistd.h>

@interface NSObject (OwnedHostedOAuthAPI)
- (id)initWithUxContext:(id)context telemetry:(id)telemetry configuration:(id)config hideWebview:(BOOL)hide;
- (void)setNavigationEventSink:(id)sink;
- (void)webView:(id)view decidePolicyForNavigationResponse:(id)response decisionHandler:(void (^)(NSInteger))handler;
@end

@interface OwnedHostContext : NSObject
@property(nonatomic, retain) NSViewController *viewController;
@end
@implementation OwnedHostContext
@synthesize viewController;
- (NSRect)frame { return viewController.view.frame; }
- (void)addSubview:(NSView *)view { [viewController.view addSubview:view]; }
- (void)dealloc { [viewController release]; [super dealloc]; }
@end

@interface OwnedHostedAction : NSObject
@property(nonatomic, retain) NSURLRequest *request;
@end
@implementation OwnedHostedAction
@synthesize request;
- (void)dealloc { [request release]; [super dealloc]; }
@end

@interface OwnedHostedResponse : NSObject
@property(nonatomic, retain) NSURLResponse *response;
@end
@implementation OwnedHostedResponse
@synthesize response;
- (BOOL)isForMainFrame { return YES; }
- (void)dealloc { [response release]; [super dealloc]; }
@end

@interface OwnedNavigationSink : NSObject {
@public
    NSUInteger navigating, navigated;
    NSString *lastTarget;
}
@end
@implementation OwnedNavigationSink
- (BOOL)onNavigating:(NSString *)target {
    ++navigating;
    [lastTarget release];
    lastTarget = [target copy];
    return ![target hasPrefix:@"https://example.invalid/owned-callback?"];
}
- (void)onNavigated:(NSString *)target error:(NSError *)error {
    ++navigated;
    [lastTarget release];
    lastTarget = [target copy];
}
- (void)dealloc { [lastTarget release]; [super dealloc]; }
@end

int main(void) {
    alarm(20);
    @autoreleasepool {
        NSBundle *bundle = [NSBundle bundleWithPath:
            @"/Applications/Microsoft Word 16.113.4.app/Contents/Frameworks/mso30.framework"];
        Class actual = [bundle load] ? NSClassFromString(@"MSAIBasicHostedWebViewUIController") : Nil;
        if (!actual) return 2;

        [NSApplication sharedApplication];
        NSViewController *host = [[[NSViewController alloc] initWithNibName:nil bundle:nil] autorelease];
        host.view = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 580, 672)] autorelease];
        OwnedHostContext *context = [[[OwnedHostContext alloc] init] autorelease];
        context.viewController = host;
        id configuration = [[[OwnedHostedConfiguration alloc] init] autorelease];
        id controller = [[actual alloc] initWithUxContext:context
            telemetry:[[[OwnedTelemetry alloc] init] autorelease]
            configuration:configuration hideWebview:NO];
        if (!controller) return 3;

        OwnedNavigationSink *sink = [[[OwnedNavigationSink alloc] init] autorelease];
        [controller setNavigationEventSink:sink];
        NSArray *targets = @[
            @"https://example.invalid/owned-authorize",
            @"https://example.invalid/owned-callback?code=owned%2Bcode%3D%26%25&state=owned-state"
        ];
        BOOL routing = YES, preserved = YES;
        for (NSUInteger index = 0; index < targets.count; ++index) {
            OwnedHostedAction *action = [[[OwnedHostedAction alloc] init] autorelease];
            action.request = [NSURLRequest requestWithURL:[NSURL URLWithString:targets[index]]];
            __block NSUInteger decisions = 0;
            __block NSInteger policy = -1;
            [controller webView:host.view decidePolicyForNavigationAction:action decisionHandler:^(NSInteger choice) {
                ++decisions;
                policy = choice;
            }];
            routing &= decisions == 1 && policy == (index == 0 ? 1 : 0);
            preserved &= [sink->lastTarget isEqualToString:targets[index]];
        }

        OwnedHostedResponse *response = [[[OwnedHostedResponse alloc] init] autorelease];
        response.response = [[[NSHTTPURLResponse alloc] initWithURL:[NSURL URLWithString:targets[0]]
            statusCode:200 HTTPVersion:@"HTTP/1.1" headerFields:@{}] autorelease];
        __block NSUInteger responses = 0;
        [controller webView:host.view decidePolicyForNavigationResponse:response decisionHandler:^(NSInteger policy) {
            responses += policy == 1;
        }];
        preserved &= [sink->lastTarget isEqualToString:targets[0]];
        BOOL callbacks = sink->navigating == 2 && sink->navigated == 1 && responses == 1;

        [controller setNavigationEventSink:nil];
        [controller release];
        printf("OFFICE HOSTED OAUTH initialized=1 routing=%d URIpreserved=%d callbacks=%d\n", routing, preserved, callbacks);
        return routing && preserved && callbacks ? 0 : 4;
    }
}
