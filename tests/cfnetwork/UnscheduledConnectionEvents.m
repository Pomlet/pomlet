// A connection that is unscheduled while its reply is on the way keeps the reply until it is scheduled again,
// then delivers it; the reply arriving meanwhile must not touch the run loop source the run loops released.
// The test reruns itself under guard malloc, so a write to that freed source faults instead of passing unseen.
#import <Foundation/Foundation.h>
#include <arpa/inet.h>
#include <dispatch/dispatch.h>
#include <netinet/in.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>

extern char **environ;

static unsigned checks;
static void check(BOOL value, const char *name) {
    if (!value) {
        fprintf(stderr, "FAIL %s\n", name);
        exit(1);
    }
    ++checks;
}

@interface Client : NSObject <NSURLConnectionDataDelegate>
@property (nonatomic) NSInteger status;
@property (nonatomic, retain) NSMutableData *body;
@property (nonatomic) BOOL done;
@end

@implementation Client
- (void) connection: (NSURLConnection *) connection didReceiveResponse: (NSURLResponse *) response {
    self.status = [(NSHTTPURLResponse *) response statusCode];
    self.body = [NSMutableData data];
}
- (void) connection: (NSURLConnection *) connection didReceiveData: (NSData *) data {
    [self.body appendData: data];
}
- (void) connectionDidFinishLoading: (NSURLConnection *) connection {
    self.done = YES;
}
- (void) connection: (NSURLConnection *) connection didFailWithError: (NSError *) error {
    self.done = YES;
}
@end

static void runFor(NSTimeInterval seconds, Client *client) {
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow: seconds];
    while (!client.done && [end timeIntervalSinceNow] > 0)
        [[NSRunLoop currentRunLoop] runMode: NSDefaultRunLoopMode beforeDate: [NSDate dateWithTimeIntervalSinceNow: 0.05]];
}

int main(int argc, char **argv) {
    if (getenv("MallocProbGuard") == NULL) {
        setenv("MallocProbGuard", "1", 1);
        setenv("MallocPGuardSampleRate", "1", 1);
        execve(argv[0], argv, environ);
        perror("execve");
        return 1;
    }

    @autoreleasepool {
        int listener = socket(AF_INET, SOCK_STREAM, 0);
        struct sockaddr_in address = { .sin_family = AF_INET, .sin_addr.s_addr = htonl(INADDR_LOOPBACK) };
        socklen_t length = sizeof(address);
        check(bind(listener, (struct sockaddr *) &address, sizeof(address)) == 0 && listen(listener, 1) == 0 &&
              getsockname(listener, (struct sockaddr *) &address, &length) == 0, "local server");

        dispatch_semaphore_t requested = dispatch_semaphore_create(0), reply = dispatch_semaphore_create(0);
        dispatch_async(dispatch_get_global_queue(0, 0), ^{
            int client = accept(listener, NULL, NULL);
            char request[4096];
            size_t got = 0;
            while (got < sizeof(request) - 1) {
                ssize_t n = read(client, request + got, sizeof(request) - 1 - got);
                if (n <= 0)
                    break;
                got += n;
                request[got] = 0;
                if (strstr(request, "\r\n\r\n"))
                    break;
            }
            dispatch_semaphore_signal(requested);
            dispatch_semaphore_wait(reply, DISPATCH_TIME_FOREVER);
            const char *response = "HTTP/1.1 200 OK\r\nContent-Length: 5\r\nConnection: close\r\n\r\nhello";
            write(client, response, strlen(response));
            close(client);
        });

        NSURL *url = [NSURL URLWithString: [NSString stringWithFormat: @"http://127.0.0.1:%d/", ntohs(address.sin_port)]];
        Client *client = [[Client new] autorelease];
        NSURLConnection *connection = [[NSURLConnection alloc] initWithRequest: [NSURLRequest requestWithURL: url]
                                                                      delegate: client
                                                              startImmediately: NO];
        NSRunLoop *loop = [NSRunLoop currentRunLoop];
        [connection scheduleInRunLoop: loop forMode: NSDefaultRunLoopMode];
        [connection start];
        check(dispatch_semaphore_wait(requested, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC)) == 0,
              "the request reaches the server");

        [connection unscheduleFromRunLoop: loop forMode: NSDefaultRunLoopMode];
        dispatch_semaphore_signal(reply);
        runFor(1, client);
        check(!client.done && client.status == 0, "nothing is delivered while the connection is unscheduled");

        [connection scheduleInRunLoop: loop forMode: NSDefaultRunLoopMode];
        runFor(10, client);
        check(client.done && client.status == 200, "the reply is delivered once the connection is scheduled again");
        check([client.body isEqual: [@"hello" dataUsingEncoding: NSUTF8StringEncoding]], "the reply's body");

        [connection release];
        close(listener);
    }
    printf("PASS UnscheduledConnectionEvents (%u checks)\n", checks);
    return 0;
}
