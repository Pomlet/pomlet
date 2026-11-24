#import <Foundation/Foundation.h>
#import <Security/SecProtocolTypes.h>
#include <dispatch/dispatch.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

@interface NSObject (OwnedOfficeTLSAPI)
+ (id)getDefault;
- (id)initWithConfiguration:(id)configuration;
- (NSURLSession *)newURLSessionWithConfiguration:(id)configuration;
@end

// Both APIs describe the same bounds, with different enum encodings.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
static BOOL checkAliases(void) {
    const SSLProtocol legacy[] = {kTLSProtocol1, kTLSProtocol11, kTLSProtocol12, kTLSProtocol13};
    const tls_protocol_version_t modern[] = {
        tls_protocol_version_TLSv10, tls_protocol_version_TLSv11,
        tls_protocol_version_TLSv12, tls_protocol_version_TLSv13};
    NSURLSessionConfiguration *configuration = [NSURLSessionConfiguration ephemeralSessionConfiguration];
    BOOL passed = YES;
    for (unsigned i = 0; i < sizeof(legacy) / sizeof(legacy[0]); ++i) {
        configuration.TLSMinimumSupportedProtocol = legacy[i];
        configuration.TLSMaximumSupportedProtocol = legacy[i];
        passed &= configuration.TLSMinimumSupportedProtocolVersion == modern[i] &&
            configuration.TLSMaximumSupportedProtocolVersion == modern[i];
        configuration.TLSMinimumSupportedProtocolVersion = modern[i];
        configuration.TLSMaximumSupportedProtocolVersion = modern[i];
        passed &= configuration.TLSMinimumSupportedProtocol == legacy[i] &&
            configuration.TLSMaximumSupportedProtocol == legacy[i];
    }
    configuration.TLSMinimumSupportedProtocolVersion = 0;
    configuration.TLSMaximumSupportedProtocolVersion = 0;
    passed &= configuration.TLSMinimumSupportedProtocol == kSSLProtocolUnknown &&
        configuration.TLSMaximumSupportedProtocol == kSSLProtocolUnknown;
    printf("SESSION TLS aliases=%d\n", passed);
    return passed;
}
#pragma clang diagnostic pop

static BOOL checkSnapshots(void) {
    NSURLSessionConfiguration *first = [NSURLSessionConfiguration defaultSessionConfiguration];
    tls_protocol_version_t originalMinimum = first.TLSMinimumSupportedProtocolVersion;
    tls_protocol_version_t originalMaximum = first.TLSMaximumSupportedProtocolVersion;
    NSTimeInterval originalTimeout = first.timeoutIntervalForRequest;
    first.TLSMinimumSupportedProtocolVersion = tls_protocol_version_TLSv11;
    first.TLSMaximumSupportedProtocolVersion = tls_protocol_version_TLSv13;
    first.timeoutIntervalForRequest = 17;
    first.HTTPAdditionalHeaders = @{@"X-Owned-TLS": @"first"};
    NSURLSessionConfiguration *fresh = [NSURLSessionConfiguration defaultSessionConfiguration];
    NSURLSessionConfiguration *ephemeral = [NSURLSessionConfiguration ephemeralSessionConfiguration];
    BOOL isolated = first != fresh && first != ephemeral &&
        fresh.TLSMinimumSupportedProtocolVersion == originalMinimum &&
        fresh.TLSMaximumSupportedProtocolVersion == originalMaximum &&
        ephemeral.TLSMinimumSupportedProtocolVersion == originalMinimum &&
        ephemeral.TLSMaximumSupportedProtocolVersion == originalMaximum &&
        fresh.timeoutIntervalForRequest == originalTimeout &&
        [fresh.HTTPAdditionalHeaders objectForKey:@"X-Owned-TLS"] == nil &&
        [ephemeral.HTTPAdditionalHeaders objectForKey:@"X-Owned-TLS"] == nil;

    NSURLSessionConfiguration *copy = [first copy];
    first.TLSMinimumSupportedProtocolVersion = tls_protocol_version_TLSv12;
    first.timeoutIntervalForRequest = 23;
    first.HTTPAdditionalHeaders = @{@"X-Owned-TLS": @"changed"};
    BOOL copied = copy != first && copy.TLSMinimumSupportedProtocolVersion == tls_protocol_version_TLSv11 &&
        copy.TLSMaximumSupportedProtocolVersion == tls_protocol_version_TLSv13 &&
        copy.timeoutIntervalForRequest == 17 &&
        [[copy.HTTPAdditionalHeaders objectForKey:@"X-Owned-TLS"] isEqualToString:@"first"];

    NSURLSession *session = [NSURLSession sessionWithConfiguration:copy];
    copy.TLSMinimumSupportedProtocolVersion = tls_protocol_version_TLSv10;
    copy.timeoutIntervalForRequest = 29;
    copy.HTTPAdditionalHeaders = @{};
    NSURLSessionConfiguration *snapshot = session.configuration;
    BOOL snapshotted = snapshot != copy &&
        snapshot.TLSMinimumSupportedProtocolVersion == tls_protocol_version_TLSv11 &&
        snapshot.TLSMaximumSupportedProtocolVersion == tls_protocol_version_TLSv13 &&
        snapshot.timeoutIntervalForRequest == 17 &&
        [[snapshot.HTTPAdditionalHeaders objectForKey:@"X-Owned-TLS"] isEqualToString:@"first"];
    snapshot.TLSMinimumSupportedProtocolVersion = tls_protocol_version_TLSv12;
    snapshot.timeoutIntervalForRequest = 31;
    BOOL getterIsolated = session.configuration.TLSMinimumSupportedProtocolVersion == tls_protocol_version_TLSv11 &&
        session.configuration.timeoutIntervalForRequest == 17;
    [session invalidateAndCancel];
    [copy release];
    printf("SESSION TLS defaultsIsolated=%d copied=%d sessionSnapshot=%d getterIsolated=%d\n",
        isolated, copied, snapshotted, getterIsolated);
    return isolated && copied && snapshotted && getterIsolated;
}

static BOOL checkOwnedRequest(NSURLSession *session, NSURL *url, BOOL expectError, NSInteger expectedCode) {
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    __block BOOL valid = NO;
    NSURLRequest *request = [NSURLRequest requestWithURL:url
        cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:5];
    NSURLSessionDataTask *task = [session dataTaskWithRequest:request
        completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
            BOOL transportError = error != nil;
            valid = expectError ? transportError && error.code == expectedCode :
                error == nil && [(NSHTTPURLResponse *)response statusCode] == 200;
            // The request is exclusively a caller-owned loopback TLS fixture.
            // Report no URL, headers, response contents or exception details.
            printf("SESSION TLS requestCompleted=1 errorDomain=%s errorCode=%ld passed=%d\n",
                error ? [error.domain UTF8String] : "none", (long)error.code, valid);
            dispatch_semaphore_signal(done);
        }];
    [task resume];
    BOOL completed = dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 8 * NSEC_PER_SEC)) == 0;
    if (completed)
        dispatch_release(done);
    else {
        [task cancel];
        // A late callback can still signal this semaphore before process exit.
        puts("SESSION TLS requestCompleted=0");
    }
    return completed && valid;
}

int main(int argc, char **argv) {
    setvbuf(stdout, NULL, _IOLBF, 0);
    @autoreleasepool {
        if (argc > 4) return 2;
        BOOL publicDiscovery = argc == 2 && !strcmp(argv[1], "public-discovery");
        NSURL *url = publicDiscovery ? [NSURL URLWithString:
            @"https://login.microsoftonline.com/common/v2.0/.well-known/openid-configuration"] :
            (argc >= 2 ? [NSURL URLWithString:[NSString stringWithUTF8String:argv[1]]] : nil);
        if (argc >= 2 && !publicDiscovery && (!url ||
                ![@[@"https", @"http"] containsObject:url.scheme] ||
                ![url.host isEqualToString:@"127.0.0.1"] || url.user || url.password || url.query || url.fragment))
            return 2;
        char *end = NULL;
        NSInteger expectedCode = argc >= 3 ? strtol(argv[2], &end, 10) : 0;
        if (argc >= 3 && (!argv[2][0] || !end || *end)) return 2;
        NSString *mode = argc == 4 ? [NSString stringWithUTF8String:argv[3]] : nil;
        if (mode && ![@[@"owned-max11", @"owned-min13", @"owned-invalid-range"] containsObject:mode]) return 2;

        BOOL aliases = NO, snapshots = NO;
        @try {
            aliases = checkAliases();
            snapshots = checkSnapshots();
        } @catch (NSException *exception) {
            puts("SESSION TLS configurationException=1");
        }

        NSBundle *office = [NSBundle bundleWithPath:
            @"/Applications/Microsoft Word 16.113.4.app/Contents/Frameworks/mso30.framework"];
        if (![office load]) return 2;
        BOOL factoryPassed = NO;
        NSURLSession *session = nil;
        @try {
            id configuration = [NSClassFromString(@"MSAIAuthConfigurationInternal") getDefault];
            id factory = [[[NSClassFromString(@"MSAIHttpClientFactoryImpl") alloc]
                initWithConfiguration:configuration] autorelease];
            session = [factory newURLSessionWithConfiguration:configuration];
            factoryPassed = session && session.configuration.TLSMinimumSupportedProtocolVersion == tls_protocol_version_TLSv12;
            printf("SESSION TLS factorySession=%d factoryMinimumTLS12=%d\n", session != nil, factoryPassed);
            if (mode && factoryPassed) {
                NSURLSessionConfiguration *bounds = session.configuration;
                bounds.TLSMinimumSupportedProtocolVersion = [mode isEqualToString:@"owned-max11"] ?
                    tls_protocol_version_TLSv10 : tls_protocol_version_TLSv12;
                bounds.TLSMaximumSupportedProtocolVersion = tls_protocol_version_TLSv11;
                if ([mode isEqualToString:@"owned-min13"]) {
                    bounds.TLSMinimumSupportedProtocolVersion = tls_protocol_version_TLSv13;
                    bounds.TLSMaximumSupportedProtocolVersion = 0;
                }
                [session invalidateAndCancel];
                [session release];
                session = [[NSURLSession sessionWithConfiguration:bounds] retain];
            }
            if (url && factoryPassed)
                factoryPassed &= checkOwnedRequest(session, url, argc >= 3, expectedCode);
            [session invalidateAndCancel];
        } @catch (NSException *exception) {
            puts("SESSION TLS factoryException=1");
            factoryPassed = NO;
        }
        [session release];
        BOOL passed = aliases && snapshots && factoryPassed;
        printf("SESSION TLS passed=%d\n", passed);
        return passed ? 0 : 1;
    }
}
