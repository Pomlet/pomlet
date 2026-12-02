#import <Foundation/Foundation.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

static _Atomic(BOOL) completed;
static _Atomic(NSInteger) responseStatus, errorCode;

@interface LicensingNoRedirect : NSObject <NSURLSessionTaskDelegate>
@end

@implementation LicensingNoRedirect
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task
    willPerformHTTPRedirection:(NSHTTPURLResponse *)response newRequest:(NSURLRequest *)request
    completionHandler:(void (^)(NSURLRequest *))completionHandler {
    completionHandler(nil);
}
@end

int main(void) {
    alarm(25);
    @autoreleasepool {
        if (!getenv("POMLET_OWNED_CACHE_PREFIX") ||
            ![[NSFileManager defaultManager] fileExistsAtPath:@"/private/var/db/pomlet-owned-cache-marker"]) return 2;

        // Fixed public service root, no identity, authentication headers or body.
        // An HTTP error still proves DNS, TLS verification and HTTP transport.
        NSURL *url = [NSURL URLWithString:@"https://ols.officeapps.live.com/"];
        NSURLRequest *request = [NSURLRequest requestWithURL:url
            cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:12];
        LicensingNoRedirect *delegate = [[[LicensingNoRedirect alloc] init] autorelease];
        NSURLSession *session = [NSURLSession sessionWithConfiguration:
            [NSURLSessionConfiguration ephemeralSessionConfiguration] delegate:delegate delegateQueue:nil];
        NSURLSessionDataTask *task = [session dataTaskWithRequest:request
            completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
                responseStatus = [response isKindOfClass:[NSHTTPURLResponse class]] ?
                    [(NSHTTPURLResponse *)response statusCode] : 0;
                errorCode = error.code;
                atomic_store_explicit(&completed, YES, memory_order_release);
            }];
        [task resume];
        NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:16];
        while (!atomic_load_explicit(&completed, memory_order_acquire) && deadline.timeIntervalSinceNow > 0)
            [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.02]];
        [session invalidateAndCancel];

        BOOL finished = atomic_load_explicit(&completed, memory_order_acquire);
        BOOL transport = finished && errorCode == 0 && responseStatus >= 100 && responseStatus <= 599;
        printf("LICENSING ENDPOINT completed=%d httpStatus=%ld errorCode=%ld transportAvailable=%d\n",
            finished, (long)responseStatus, (long)errorCode, transport);
        return transport ? 0 : 1;
    }
}
