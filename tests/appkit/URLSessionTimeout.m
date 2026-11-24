#import <Foundation/Foundation.h>
#include <arpa/inet.h>
#include <errno.h>
#include <dispatch/dispatch.h>
#include <pthread.h>
#include <stdio.h>
#include <string.h>
#include <sys/select.h>
#include <sys/socket.h>
#include <unistd.h>

struct Server {
    int listener;
    BOOL stall;
    BOOL unknownLength;
};

static void *serve(void *context)
{
    struct Server *server = context;
    fd_set sockets;
    FD_ZERO(&sockets);
    FD_SET(server->listener, &sockets);
    struct timeval wait = {.tv_sec = 5};
    if (select(server->listener + 1, &sockets, NULL, NULL, &wait) == 1) {
        struct sockaddr_in peer;
        socklen_t peerLength = sizeof(peer);
        int client = accept(server->listener, (struct sockaddr *)&peer, &peerLength);
        if (client >= 0) {
            struct timeval timeout = {.tv_sec = 2};
            setsockopt(client, SOL_SOCKET, SO_RCVTIMEO, &timeout, sizeof(timeout));
            char request[1024];
            if (read(client, request, sizeof(request)) > 0) {
                if (server->stall)
                    usleep(1000000);
                else {
                    const char *reply = server->unknownLength ?
                        "HTTP/1.1 200 OK\r\nConnection: close\r\n\r\ndone" :
                        "HTTP/1.1 200 OK\r\nContent-Length: 4\r\nConnection: close\r\n\r\ndone";
                    write(client, reply, strlen(reply));
                }
            }
            close(client);
        }
    }
    return NULL;
}

static BOOL checkRequest(BOOL stall, BOOL unknownLength)
{
    struct Server server = {.listener = socket(AF_INET, SOCK_STREAM, 0),
                            .stall = stall, .unknownLength = unknownLength};
    if (server.listener < 0) {
        printf("SERVER socket failed errno=%d\n", errno);
        return NO;
    }

    struct sockaddr_in address = {.sin_len = sizeof(address), .sin_family = AF_INET,
                                 .sin_addr.s_addr = htonl(INADDR_LOOPBACK)};
    socklen_t size = sizeof(address);
    if (bind(server.listener, (struct sockaddr *)&address, size) ||
        getsockname(server.listener, (struct sockaddr *)&address, &size) || listen(server.listener, 1)) {
        printf("SERVER setup failed errno=%d\n", errno);
        close(server.listener);
        return NO;
    }

    pthread_t thread;
    int threadError = pthread_create(&thread, NULL, serve, &server);
    if (threadError) {
        printf("SERVER thread failed error=%d\n", threadError);
        close(server.listener);
        return NO;
    }

    NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:@"http://127.0.0.1:%u/", ntohs(address.sin_port)]];
    NSURLRequest *request = [NSURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:stall ? 0.25 : 3.0];
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    __block BOOL valid = NO;
    __block NSURLSessionDataTask *task = nil;
    task = [[NSURLSession sharedSession] dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        valid = stall ? [error.domain isEqual:NSURLErrorDomain] && error.code == NSURLErrorTimedOut :
                        error == nil && [(NSHTTPURLResponse *)response statusCode] == 200 &&
                        [data isEqual:[@"done" dataUsingEncoding:NSUTF8StringEncoding]] &&
                        response.expectedContentLength == (unknownLength ? NSURLSessionTransferSizeUnknown : 4) &&
                        task.countOfBytesExpectedToReceive == response.expectedContentLength &&
                        task.countOfBytesReceived == 4;
        printf("SESSION TIMEOUT stall=%d unknownLength=%d status=%ld bytes=%lu error=%ld pass=%d\n",
               stall, unknownLength, (long)[(NSHTTPURLResponse *)response statusCode],
               (unsigned long)data.length, (long)error.code, valid);
        dispatch_semaphore_signal(done);
    }];
    [task resume];
    BOOL completed = dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)) == 0;
    if (completed)
        dispatch_release(done);
    else
        [task cancel];

    if (!completed)
        puts("SESSION callback did not complete");
    pthread_join(thread, NULL);
    close(server.listener);
    return completed && valid;
}

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    @autoreleasepool {
        NSURL *url = [NSURL URLWithString:@"https://example.invalid/"];
        NSHTTPURLResponse *empty = [[[NSHTTPURLResponse alloc] initWithURL:url statusCode:200
            HTTPVersion:@"HTTP/1.1" headerFields:@{@"content-length": @"0"}] autorelease];
        NSHTTPURLResponse *chunked = [[[NSHTTPURLResponse alloc] initWithURL:url statusCode:200
            HTTPVersion:@"HTTP/1.1" headerFields:@{@"Transfer-Encoding": @"chunked"}] autorelease];
        BOOL headers = empty.expectedContentLength == 0 &&
            chunked.expectedContentLength == NSURLSessionTransferSizeUnknown;
        printf("RESPONSE LENGTH explicitZero=%d chunkedUnknown=%d\n",
               empty.expectedContentLength == 0,
               chunked.expectedContentLength == NSURLSessionTransferSizeUnknown);

        BOOL timeout = checkRequest(YES, NO);
        BOOL recovery = checkRequest(NO, NO);
        BOOL unknown = checkRequest(NO, YES);
        return headers && timeout && recovery && unknown ? 0 : 1;
    }
}
