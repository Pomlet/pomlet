#import <Foundation/Foundation.h>
#include <arpa/inet.h>
#include <netinet/in.h>
#include <poll.h>
#include <pthread.h>
#include <signal.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>

@interface NSObject (OwnedOfficeHTTPAPI)
- (id)initWithIsEphemeral:(BOOL)ephemeral isOnprem:(BOOL)onprem;
- (id)createHttpClient;
- (id)createHttpClientWithConfiguration:(id)configuration;
- (id)initWithMethod:(NSInteger)method requestUri:(NSString *)uri timeoutInSeconds:(short)timeout
    headers:(id)headers content:(NSData *)content;
- (id)sendRequestAsync:(id)request eventSink:(id)sink;
- (NSInteger)statusCode;
- (NSData *)content;
@end

static const char requestBody[] = "fixture=owned-only";
static _Atomic(NSUInteger) providerRequests, providerBodies;

// The provider lives in the same disposable Darwin process/network namespace.
// It accepts exactly two owned POSTs and never prints request bytes.
static void *ownedProvider(void *context) {
    int listener = *(int *)context;
    for (unsigned request = 0; request < 2; ++request) {
        struct pollfd pending = {listener, POLLIN, 0};
        if (poll(&pending, 1, 10000) != 1) break;
        // Darling's current accept shim requires address/length storage.
        struct sockaddr_in peer = {0};
        socklen_t peerLength = sizeof(peer);
        int connection = accept(listener, (struct sockaddr *)&peer, &peerLength);
        if (connection < 0) break;
        int one = 1;
        setsockopt(connection, SOL_SOCKET, SO_NOSIGPIPE, &one, sizeof(one));
        struct timeval timeout = {5, 0};
        setsockopt(connection, SOL_SOCKET, SO_RCVTIMEO, &timeout, sizeof(timeout));
        char input[8192] = {0};
        size_t used = 0;
        char *body = NULL;
        while (used < sizeof(input) - 1) {
            ssize_t count = recv(connection, input + used, sizeof(input) - used - 1, 0);
            if (count <= 0) break;
            used += count;
            input[used] = 0;
            body = strstr(input, "\r\n\r\n");
            if (body && used - (size_t)(body + 4 - input) >= sizeof(requestBody) - 1) break;
        }
        ++providerRequests;
        if (!strncmp(input, "POST /owned-delayed-post HTTP/", sizeof("POST /owned-delayed-post HTTP/") - 1) && body &&
            used - (size_t)(body + 4 - input) >= sizeof(requestBody) - 1 && !memcmp(body + 4, requestBody, sizeof(requestBody) - 1)) ++providerBodies;
        usleep(350000);
        const char response[] = "HTTP/1.1 200 OK\r\nContent-Type: application/octet-stream\r\n"
            "Content-Length: 15\r\nConnection: close\r\n\r\nowned-http-body";
        size_t sent = 0;
        while (sent < sizeof(response) - 1) {
            ssize_t count = send(connection, response + sent, sizeof(response) - 1 - sent, 0);
            if (count <= 0) break;
            sent += count;
        }
        close(connection);
    }
    close(listener);
    return NULL;
}

// Office's DTO consumes its header-collection protocol rather than NSDictionary.
@interface OwnedOfficeHTTPHeaders : NSObject <NSCopying>
@end
@implementation OwnedOfficeHTTPHeaders
- (NSDictionary *)nsDictionary { return @{@"Content-Type": @"application/x-www-form-urlencoded"}; }
- (id)copyWithZone:(NSZone *)zone { return [self retain]; }
@end

@interface OwnedOfficeHTTPSink : NSObject <NSURLSessionDelegate> {
@public
    _Atomic(NSUInteger) responses, invalidations, cancellations;
    _Atomic(BOOL) invalidatedBeforeResponse, responseValid, responseError;
}
- (void)noteBody:(NSData *)data status:(NSInteger)status;
@end
@implementation OwnedOfficeHTTPSink
- (void)noteBody:(NSData *)data status:(NSInteger)status {
    responseValid = status == 200 && [data isEqualToData:
        [@"owned-http-body" dataUsingEncoding:NSUTF8StringEncoding]];
    atomic_fetch_add_explicit(&responses, 1, memory_order_release);
}
- (void)onCompleted:(id)error response:(id)response {
    puts("OFFICE HTTP STAGE callback=1");
    responseError = error != nil;
    [self noteBody:[response content] status:[response statusCode]];
}
- (void)onCanceled:(id)task { ++cancellations; }
- (id)onCredentialsRequired { return nil; }
- (void)URLSession:(NSURLSession *)session didBecomeInvalidWithError:(NSError *)error {
    if (!atomic_load_explicit(&responses, memory_order_acquire)) invalidatedBeforeResponse = YES;
    atomic_fetch_add_explicit(&invalidations, 1, memory_order_release);
}
@end

static void waitFor(OwnedOfficeHTTPSink *sink, BOOL invalidation) {
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:8];
    while ((!atomic_load_explicit(&sink->responses, memory_order_acquire) ||
            (invalidation && !atomic_load_explicit(&sink->invalidations, memory_order_acquire))) &&
            [deadline timeIntervalSinceNow] > 0)
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.02]];
}

int main(void) {
    setvbuf(stdout, NULL, _IOLBF, 0);
    // A cancelled client must not terminate its own disposable HTTP provider.
    signal(SIGPIPE, SIG_IGN);
    @autoreleasepool {
        NSBundle *office = [NSBundle bundleWithPath:
            @"/Applications/Microsoft Word 16.113.4.app/Contents/Frameworks/mso30.framework"];
        if (![office load]) return 2;
        int listener = socket(AF_INET, SOCK_STREAM, 0);
        struct sockaddr_in address = {0};
        address.sin_len = sizeof(address);
        address.sin_family = AF_INET;
        address.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
        if (listener < 0 || bind(listener, (struct sockaddr *)&address, sizeof(address)) || listen(listener, 2)) return 2;
        socklen_t length = sizeof(address);
        if (getsockname(listener, (struct sockaddr *)&address, &length)) return 2;
        if (getenv("POMLET_OWNED_HTTP_PAUSE")) {
            printf("OFFICE HTTP PAUSE seconds=45 pid=%d\n", getpid());
            sleep(45);
        }
        pthread_t provider;
        if (pthread_create(&provider, NULL, ownedProvider, &listener)) return 2;
        puts("OFFICE HTTP STAGE provider=1");
        NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:
            @"http://127.0.0.1:%u/owned-delayed-post", ntohs(address.sin_port)]];
        NSData *body = [NSData dataWithBytes:requestBody length:sizeof(requestBody) - 1];
        id configuration = [[[NSClassFromString(@"MOAOneAuthHttpClientConfiguration") alloc]
            initWithIsEphemeral:YES isOnprem:NO] autorelease];
        id factory = [[[NSClassFromString(@"MOAOneAuthHttpClientFactoryImpl") alloc] init] autorelease];
        id client = [[factory createHttpClientWithConfiguration:configuration] retain];
        puts("OFFICE HTTP STAGE client=1");
        // POST=2 in Office's actual method table. No request input can authenticate.
        id request = [[[NSClassFromString(@"MOAOneAuthHttpRequest") alloc] initWithMethod:2
            requestUri:url.absoluteString timeoutInSeconds:5
            headers:[[[OwnedOfficeHTTPHeaders alloc] init] autorelease] content:body] autorelease];
        OwnedOfficeHTTPSink *officeSink = [[OwnedOfficeHTTPSink alloc] init];
        BOOL requestException = NO, cleanupException = NO, cancelException = NO;
        id task = nil;
        @try { task = [[client sendRequestAsync:request eventSink:officeSink] retain]; }
        @catch (NSException *exception) { requestException = YES; }
        puts("OFFICE HTTP STAGE requestSent=1");
        waitFor(officeSink, NO);
        printf("OFFICE HTTP STAGE response=%lu valid=%d providerRequests=%lu\n", officeSink->responses,
            officeSink->responseValid, providerRequests);
        BOOL officeResponse = officeSink->responseValid && officeSink->responses == 1 &&
            !officeSink->responseError && !officeSink->cancellations;

        // Configured MOA sessions use delegate=nil. Observe real drain ordering
        // separately with a supported session delegate, using the same provider.
        OwnedOfficeHTTPSink *orderSink = [[OwnedOfficeHTTPSink alloc] init];
        NSURLSession *session = [NSURLSession sessionWithConfiguration:
            [NSURLSessionConfiguration ephemeralSessionConfiguration] delegate:orderSink delegateQueue:nil];
        NSMutableURLRequest *direct = [NSMutableURLRequest requestWithURL:url];
        direct.HTTPMethod = @"POST";
        direct.HTTPBody = body;
        NSURLSessionDataTask *directTask = [session dataTaskWithRequest:direct
            completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
                orderSink->responseError = error != nil;
                [orderSink noteBody:data status:[(NSHTTPURLResponse *)response statusCode]];
            }];
        puts("OFFICE HTTP STAGE direct=1");
        [directTask resume];
        [session finishTasksAndInvalidate];
        waitFor(orderSink, YES);
        @try { [session invalidateAndCancel]; }
        @catch (NSException *exception) { cancelException = YES; }

        puts("OFFICE HTTP STAGE directFinished=1");
        // Actual Office shared-client destruction calls invalidateAndCancel.
        // Drain its factory return's autorelease before the guarded final release.
        NSAutoreleasePool *inner = [[NSAutoreleasePool alloc] init];
        id sharedClient = [[factory createHttpClient] retain];
        puts("OFFICE HTTP STAGE shared=1");
        [inner drain];
        @try { [sharedClient release]; }
        @catch (NSException *exception) { cleanupException = YES; }
        pthread_join(provider, NULL);
        BOOL ordered = orderSink->responseValid && orderSink->responses == 1 &&
            orderSink->invalidations == 1 && !orderSink->invalidatedBeforeResponse &&
            !orderSink->responseError && !orderSink->cancellations;
        BOOL passed = officeResponse && ordered && providerRequests == 2 && providerBodies == 2 &&
            !requestException && !cleanupException && !cancelException;
        printf("OFFICE HTTP LIFECYCLE officeResponse=%d requestException=%d ordered=%d early=%d invalidations=%lu officeCleanupException=%d cancelException=%d providerRequests=%lu ownedBodies=%lu pass=%d\n",
            officeResponse, requestException, ordered, orderSink->invalidatedBeforeResponse,
            orderSink->invalidations, cleanupException, cancelException, providerRequests, providerBodies, passed);
        [task release];
        [client release];
        [officeSink release];
        [orderSink release];
        return passed ? 0 : 1;
    }
}
