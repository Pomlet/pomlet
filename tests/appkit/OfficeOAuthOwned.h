#import <AppKit/AppKit.h>
#import <Foundation/Foundation.h>
#import <objc/runtime.h>

// Shared owned inputs for isolated tests of Office's real browser controller.
// Inputs owned by the fixtures, including a telemetry collector with no storage.
// Each caller chooses which actual Office completion boundary it exercises.
@interface NSObject (OwnedOAuthAPI)
- (id)initWithStartUri:(NSURL *)start endUri:(NSURL *)end headers:(id)headers
    authParameters:(id)parameters authConfiguration:(id)configuration
    systemUtils:(id)utils webview:(id)view javascriptInjection:(id)javascript telemetry:(id)telemetry;
- (void)webView:(id)view decidePolicyForNavigationAction:(id)action
    decisionHandler:(void (^)(NSInteger))handler;
@end

@interface OwnedBrowserRect : NSObject
@end
@implementation OwnedBrowserRect
- (int)getX { return 0; }
- (int)getY { return 0; }
- (int)getWidth { return 580; }
- (int)getHeight { return 672; }
@end

@interface OwnedBrowserUtils : NSObject
@end
@implementation OwnedBrowserUtils
- (id)calculateBrowserRect:(id)parameters { return [[[OwnedBrowserRect alloc] init] autorelease]; }
@end

@interface OwnedHeaders : NSObject
@end
@implementation OwnedHeaders
- (NSDictionary *)nsDictionary { return @{}; }
@end

@interface OwnedParameters : NSObject
@end
@implementation OwnedParameters
- (NSUUID *)getCorrelationId {
    return [[[NSUUID alloc] initWithUUIDString:@"12345678-1234-4234-8234-123456789abc"] autorelease];
}
- (id)getUsername { return nil; }
- (id)getPassword { return nil; }
- (NSURL *)getRedirectUri { return [NSURL URLWithString:@"https://example.invalid/owned-callback"]; }
- (id)getDeviceOnboardingBlobJson { return nil; }
- (NSInteger)getAuthorizationType { return 0; }
@end

@interface OwnedHostedConfiguration : NSObject
@end
@implementation OwnedHostedConfiguration
- (NSString *)webAuthDidFinishLoadNotificationName { return @"OwnedOAuthDidFinish"; }
- (NSString *)webAuthDidFailNotificationName { return @"OwnedOAuthDidFail"; }
- (NSString *)webAuthDidStartLoadNotificationName { return @"OwnedOAuthDidStart"; }
- (int)getHttpConnectTimeout { return 5; }
@end

@interface OwnedTelemetry : NSObject
@end
@implementation OwnedTelemetry
- (void)incrementBrowserNavigationCount {}
- (void)addStep:(id)step timestamp:(NSDate *)timestamp {}
- (void)appendExecutionFlow:(int)step {}
@end


static id ownedOAuthController(Class fixture, NSURL *start, NSURL *end, id view)
{
    return [[fixture alloc] initWithStartUri:start endUri:end
        headers:[[[OwnedHeaders alloc] init] autorelease]
        authParameters:[[[OwnedParameters alloc] init] autorelease]
        authConfiguration:nil systemUtils:[[[OwnedBrowserUtils alloc] init] autorelease]
        webview:view javascriptInjection:nil telemetry:[[[OwnedTelemetry alloc] init] autorelease]];
}
