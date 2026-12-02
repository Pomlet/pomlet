#import <Foundation/Foundation.h>
#include <arpa/inet.h>
#include <dispatch/dispatch.h>
#include <pthread.h>
#include <stdbool.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/select.h>
#include <sys/socket.h>
#include <unistd.h>

static BOOL waitFor(dispatch_semaphore_t semaphore, double seconds)
{
    return dispatch_semaphore_wait(semaphore,
        dispatch_time(DISPATCH_TIME_NOW, (int64_t)(seconds * NSEC_PER_SEC))) == 0;
}

struct Server {
    int listener;
    pthread_t thread;
    dispatch_semaphore_t accepted, release, closed;
    atomic_bool stopped;
    atomic_uint requests;
    BOOL redirect;
    unsigned short port;
};

static int acceptClient(struct Server *server)
{
    for (unsigned attempt = 0; attempt < 250; ++attempt) {
        if (atomic_load(&server->stopped)) return -1;
        fd_set sockets;
        FD_ZERO(&sockets);
        FD_SET(server->listener, &sockets);
        struct timeval timeout = {.tv_usec = 20000};
        int ready = select(server->listener + 1, &sockets, NULL, NULL, &timeout);
        if (ready < 0) return -1;
        if (ready == 0) continue;

        struct sockaddr_in peer;
        socklen_t peerLength = sizeof(peer);
        return accept(server->listener, (struct sockaddr *)&peer, &peerLength);
    }
    return -1;
}

static void *serve(void *context)
{
    struct Server *server = context;
    unsigned requests = server->redirect ? 2 : 1;
    for (unsigned index = 0; index < requests; ++index) {
        int client = acceptClient(server);
        if (client < 0) return NULL;
        int noSignal = 1;
        setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, &noSignal, sizeof(noSignal));
        struct timeval timeout = {.tv_sec = 2};
        setsockopt(client, SOL_SOCKET, SO_RCVTIMEO, &timeout, sizeof(timeout));
        char request[1024] = {0};
        size_t used = 0;
        while (used < sizeof(request) - 1 && !strstr(request, "\r\n")) {
            ssize_t count = read(client, request + used, sizeof(request) - 1 - used);
            if (count <= 0) break;
            used += (size_t)count;
        }
        BOOL validPath = !server->redirect || strncmp(request,
            index == 0 ? "GET /owned " : "GET /owned-final ", index == 0 ? 11 : 17) == 0;
        if (used && validPath) {
            atomic_fetch_add(&server->requests, 1);
            dispatch_semaphore_signal(server->accepted);
            if (server->redirect && index == 0) {
                char reply[256];
                int length = snprintf(reply, sizeof(reply),
                    "HTTP/1.1 302 Found\r\nLocation: http://127.0.0.1:%u/owned-final\r\n"
                    "Content-Length: 0\r\nConnection: close\r\n\r\n", server->port);
                write(client, reply, (size_t)length);
                close(client);
                continue;
            }
            // Observe actual transport closure while the response gate is held.
            // A logical cancellation callback alone cannot satisfy this check.
            for (unsigned i = 0; i < 250; ++i) {
                if (waitFor(server->release, 0)) {
                    const char *reply = "HTTP/1.1 200 OK\r\nContent-Length: 4\r\nConnection: close\r\n\r\ndone";
                    write(client, reply, strlen(reply));
                    break;
                }
                fd_set sockets;
                FD_ZERO(&sockets);
                FD_SET(client, &sockets);
                timeout = (struct timeval){.tv_usec = 20000};
                if (select(client + 1, &sockets, NULL, NULL, &timeout) == 1) {
                    ssize_t count = recv(client, request, sizeof(request), MSG_DONTWAIT);
                    if (count == 0) {
                        dispatch_semaphore_signal(server->closed);
                        break;
                    }
                }
            }
        }
        close(client);
    }
    return NULL;
}

static NSURLRequest *startServerWithRedirect(struct Server *server, BOOL redirect)
{
    atomic_init(&server->stopped, false);
    atomic_init(&server->requests, 0);
    server->redirect = redirect;
    server->listener = socket(AF_INET, SOCK_STREAM, 0);
    if (server->listener < 0) return nil;
    struct sockaddr_in address = {.sin_len = sizeof(address), .sin_family = AF_INET,
        .sin_addr.s_addr = htonl(INADDR_LOOPBACK)};
    socklen_t size = sizeof(address);
    if (bind(server->listener, (struct sockaddr *)&address, size) ||
        getsockname(server->listener, (struct sockaddr *)&address, &size) ||
        listen(server->listener, 1)) {
        close(server->listener);
        return nil;
    }
    server->port = ntohs(address.sin_port);
    server->accepted = dispatch_semaphore_create(0);
    server->release = dispatch_semaphore_create(0);
    server->closed = dispatch_semaphore_create(0);
    if (pthread_create(&server->thread, NULL, serve, server)) {
        close(server->listener);
        dispatch_release(server->accepted);
        dispatch_release(server->release);
        dispatch_release(server->closed);
        return nil;
    }
    return [NSURLRequest requestWithURL:[NSURL URLWithString:
        [NSString stringWithFormat:@"http://127.0.0.1:%u/owned", ntohs(address.sin_port)]]
        cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:5];
}

static NSURLRequest *startServer(struct Server *server)
{
    return startServerWithRedirect(server, NO);
}

static void stopServer(struct Server *server)
{
    atomic_store(&server->stopped, true);
    dispatch_semaphore_signal(server->release);
    pthread_join(server->thread, NULL);
    close(server->listener);
    dispatch_release(server->accepted);
    dispatch_release(server->release);
    dispatch_release(server->closed);
}

@interface LifecycleState : NSObject {
@public
    atomic_uint completions, invalidations, delegateDeaths, callbackDeaths;
    atomic_bool badCompletion, badOrder;
    atomic_ulong receivedBytes;
    atomic_uint taskCompletions[6];
    unsigned expected;
    BOOL cancellation;
    dispatch_semaphore_t completed, invalidated;
}
- (void)complete:(NSError *)error;
@end

@implementation LifecycleState
- (id)init {
    if ((self = [super init])) {
        atomic_init(&completions, 0); atomic_init(&invalidations, 0);
        atomic_init(&delegateDeaths, 0); atomic_init(&callbackDeaths, 0);
        atomic_init(&badCompletion, false); atomic_init(&badOrder, false);
        atomic_init(&receivedBytes, 0);
        for (unsigned index = 0; index < 6; ++index)
            atomic_init(&taskCompletions[index], 0);
        completed = dispatch_semaphore_create(0);
        invalidated = dispatch_semaphore_create(0);
    }
    return self;
}
- (void)complete:(NSError *)error {
    BOOL valid = cancellation ? [error.domain isEqualToString:NSURLErrorDomain] &&
        error.code == NSURLErrorCancelled : error == nil;
    if (!valid) atomic_store(&badCompletion, true);
    atomic_fetch_add_explicit(&completions, 1, memory_order_release);
    dispatch_semaphore_signal(completed);
}
- (void)dealloc {
    dispatch_release(completed);
    dispatch_release(invalidated);
    [super dealloc];
}
@end

@interface LifecycleDelegate : NSObject <NSURLSessionDataDelegate> {
    LifecycleState *_state;
}
- (id)initWithState:(LifecycleState *)state;
@end

@implementation LifecycleDelegate
- (id)initWithState:(LifecycleState *)state {
    if ((self = [super init])) _state = [state retain];
    return self;
}
- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task
    didReceiveResponse:(NSURLResponse *)response completionHandler:(void (^)(NSURLSessionResponseDisposition))handler {
    if ([(NSHTTPURLResponse *)response statusCode] != 200)
        atomic_store(&_state->badCompletion, true);
    handler(NSURLSessionResponseAllow);
}
- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task didReceiveData:(NSData *)data {
    atomic_fetch_add(&_state->receivedBytes, data.length);
}
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    [_state complete:error];
}
- (void)URLSession:(NSURLSession *)session didBecomeInvalidWithError:(NSError *)error {
    if (error || atomic_load_explicit(&_state->completions, memory_order_acquire) != _state->expected)
        atomic_store(&_state->badOrder, true);
    atomic_fetch_add_explicit(&_state->invalidations, 1, memory_order_release);
    dispatch_semaphore_signal(_state->invalidated);
}
- (void)dealloc {
    atomic_fetch_add(&_state->delegateDeaths, 1);
    [_state release];
    [super dealloc];
}
@end

@interface CallbackProbe : NSObject {
    LifecycleState *_state;
}
- (id)initWithState:(LifecycleState *)state;
- (void)touch;
@end
@implementation CallbackProbe
- (id)initWithState:(LifecycleState *)state {
    if ((self = [super init])) _state = [state retain];
    return self;
}
- (void)touch { }
- (void)dealloc {
    atomic_fetch_add(&_state->callbackDeaths, 1);
    [_state release];
    [super dealloc];
}
@end

static NSInteger taskCount(NSURLSession *session)
{
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    __block NSInteger count = -1;
    [session getAllTasksWithCompletionHandler:^(NSArray *tasks) {
        count = tasks.count;
        dispatch_semaphore_signal(done);
    }];
    // A missing asynchronous callback cannot leave a semaphore referenced after
    // this fixture exits, nor keep its owned socket worker alive indefinitely.
    if (!waitFor(done, 3)) _Exit(21);
    dispatch_release(done);
    return count;
}

static BOOL rejectedNewTask(NSURLSession *session, NSURLRequest *request)
{
    @try {
        NSURLSessionTask *task = [session dataTaskWithRequest:request];
        [task cancel];
        return NO;
    } @catch (NSException *exception) {
        return YES;
    }
}

static BOOL waitForRelease(LifecycleState *state, BOOL callback)
{
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:2];
    while ((!atomic_load(&state->delegateDeaths) ||
        (callback && !atomic_load(&state->callbackDeaths))) && [deadline timeIntervalSinceNow] > 0) {
        @autoreleasepool {
            [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.01]];
        }
    }
    return atomic_load(&state->delegateDeaths) == 1 &&
        (!callback || atomic_load(&state->callbackDeaths) == 1);
}

static BOOL checkFinish(void)
{
    struct Server server;
    NSURLRequest *request = startServer(&server);
    if (!request) return NO;
    LifecycleState *state = [[LifecycleState alloc] init];
    state->expected = 1;
    LifecycleDelegate *delegate = [[LifecycleDelegate alloc] initWithState:state];
    NSURLSession *session = [[NSURLSession sessionWithConfiguration:
        [NSURLSessionConfiguration ephemeralSessionConfiguration] delegate:delegate delegateQueue:nil] retain];
    [delegate release];
    NSURLSessionDataTask *task = [session dataTaskWithRequest:request];
    puts("SESSION INVALIDATION finishTaskCreated=1");
    [task resume];
    BOOL accepted = waitFor(server.accepted, 3);
    printf("SESSION INVALIDATION finishRequestAccepted=%d\n", accepted);
    BOOL tracked = taskCount(session) == 1;
    [session finishTasksAndInvalidate];
    [session finishTasksAndInvalidate];
    BOOL rejected = rejectedNewTask(session, request);
    BOOL early = waitFor(state->invalidated, .1);
    dispatch_semaphore_signal(server.release);
    BOOL completed = waitFor(state->completed, 3);
    if (!early) (void)waitFor(state->invalidated, 3);
    BOOL released = waitForRelease(state, NO);
    BOOL passed = accepted && tracked && rejected && !early && completed && released &&
        atomic_load(&state->receivedBytes) == 4 && atomic_load(&state->completions) == 1 &&
        atomic_load(&state->invalidations) == 1 && !atomic_load(&state->badOrder) &&
        !atomic_load(&state->badCompletion) && task.state == NSURLSessionTaskStateCompleted &&
        taskCount(session) == 0 && session.delegate == nil;
    printf("SESSION INVALIDATION finish=%d tracked=%d rejected=%d early=%d completed=%d released=%d invalidations=%u\n",
        passed, tracked, rejected, early, completed, released, atomic_load(&state->invalidations));
    stopServer(&server);
    [session release];
    [state release];
    return passed;
}

static BOOL checkCancel(void)
{
    struct Server server;
    NSURLRequest *request = startServer(&server);
    if (!request) return NO;
    LifecycleState *state = [[LifecycleState alloc] init];
    state->expected = 2;
    state->cancellation = YES;
    LifecycleDelegate *delegate = [[LifecycleDelegate alloc] initWithState:state];
    NSURLSession *session = [[NSURLSession sessionWithConfiguration:
        [NSURLSessionConfiguration ephemeralSessionConfiguration] delegate:delegate delegateQueue:nil] retain];
    [delegate release];
    CallbackProbe *probe = [[CallbackProbe alloc] initWithState:state];
    void (^completion)(NSData *, NSURLResponse *, NSError *) = ^(NSData *data, NSURLResponse *response, NSError *error) {
        [probe touch];
        [state complete:error];
    };
    NSURLSessionDataTask *running = [session dataTaskWithRequest:request completionHandler:completion];
    NSURLSessionDataTask *suspended = [session dataTaskWithRequest:request completionHandler:completion];
    [probe release];
    [running resume];
    BOOL accepted = waitFor(server.accepted, 3);
    BOOL tracked = taskCount(session) == 2;
    BOOL rejected;
    @autoreleasepool {
        [session invalidateAndCancel];
        [session invalidateAndCancel];
        rejected = rejectedNewTask(session, request);
    }
    BOOL first = waitFor(state->completed, 3), second = waitFor(state->completed, 3);
    BOOL invalidated = waitFor(state->invalidated, 3);
    BOOL transportClosed = waitFor(server.closed, 2);
    BOOL released = waitForRelease(state, YES);
    BOOL passed = accepted && tracked && rejected && first && second && invalidated && transportClosed && released &&
        atomic_load(&state->completions) == 2 && atomic_load(&state->invalidations) == 1 &&
        !atomic_load(&state->badOrder) && !atomic_load(&state->badCompletion) &&
        running.state == NSURLSessionTaskStateCompleted && suspended.state == NSURLSessionTaskStateCompleted &&
        taskCount(session) == 0 && session.delegate == nil;
    printf("SESSION INVALIDATION cancel=%d tracked=%d rejected=%d callbacks=%u invalidations=%u transportClosed=%d released=%d delegateDeaths=%u callbackDeaths=%u\n",
        passed, tracked, rejected, atomic_load(&state->completions), atomic_load(&state->invalidations), transportClosed, released,
        atomic_load(&state->delegateDeaths), atomic_load(&state->callbackDeaths));
    stopServer(&server);
    [session release];
    [state release];
    return passed;
}

static BOOL checkShared(void)
{
    struct Server server;
    NSURLRequest *request = startServer(&server);
    if (!request) return NO;
    NSURLSession *session = [NSURLSession sharedSession];
    [session finishTasksAndInvalidate];
    [session invalidateAndCancel];
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    __block BOOL responseValid = NO;
    NSURLSessionDataTask *task = [session dataTaskWithRequest:request
        completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
            responseValid = !error && [data isEqual:[@"done" dataUsingEncoding:NSUTF8StringEncoding]];
            dispatch_semaphore_signal(done);
        }];
    dispatch_semaphore_signal(server.release);
    [task resume];
    BOOL completed = waitFor(done, 3);
    if (!completed) _Exit(22);
    dispatch_release(done);
    BOOL passed = responseValid && session == [NSURLSession sharedSession] &&
        task.state == NSURLSessionTaskStateCompleted && taskCount(session) == 0;
    printf("SESSION INVALIDATION shared=%d\n", passed);
    stopServer(&server);
    return passed;
}

static BOOL checkRedirect(void)
{
    struct Server server;
    NSURLRequest *request = startServerWithRedirect(&server, YES);
    if (!request) return NO;
    LifecycleState *state = [[LifecycleState alloc] init];
    state->expected = 1;
    LifecycleDelegate *delegate = [[LifecycleDelegate alloc] initWithState:state];
    NSURLSession *session = [[NSURLSession sessionWithConfiguration:
        [NSURLSessionConfiguration ephemeralSessionConfiguration] delegate:delegate delegateQueue:nil] retain];
    [delegate release];
    NSURLSessionDataTask *task = [session dataTaskWithRequest:request];
    [task resume];
    [session finishTasksAndInvalidate];
    BOOL first = waitFor(server.accepted, 3);
    BOOL followed = first && waitFor(server.accepted, 3);
    if (!followed) {
        // A manager lock regression could also block cancellation. Exit the
        // disposable fixture rather than joining a deadlocked network worker.
        printf("SESSION INVALIDATION redirect=0 followed=%d\n", followed);
        _Exit(23);
    }
    BOOL early = waitFor(state->invalidated, .1);
    dispatch_semaphore_signal(server.release);
    BOOL completed = waitFor(state->completed, 3);
    BOOL invalidated = waitFor(state->invalidated, 3);
    BOOL released = waitForRelease(state, NO);
    BOOL passed = completed && invalidated && released && !early &&
        atomic_load(&server.requests) == 2 && atomic_load(&state->receivedBytes) == 4 &&
        atomic_load(&state->completions) == 1 && atomic_load(&state->invalidations) == 1 &&
        !atomic_load(&state->badOrder) && !atomic_load(&state->badCompletion) &&
        [(NSHTTPURLResponse *)task.response statusCode] == 200 && taskCount(session) == 0;
    printf("SESSION INVALIDATION redirect=%d requests=%u callbacks=%u invalidations=%u early=%d\n",
        passed, atomic_load(&server.requests), atomic_load(&state->completions),
        atomic_load(&state->invalidations), early);
    stopServer(&server);
    [session release];
    [state release];
    return passed;
}

static BOOL checkImmediateCancel(void)
{
    struct Server server;
    NSURLRequest *request = startServer(&server);
    if (!request) return NO;
    LifecycleState *state = [[LifecycleState alloc] init];
    state->expected = 6;
    state->cancellation = YES;
    LifecycleDelegate *delegate = [[LifecycleDelegate alloc] initWithState:state];
    NSURLSession *session = [[NSURLSession sessionWithConfiguration:
        [NSURLSessionConfiguration ephemeralSessionConfiguration] delegate:delegate delegateQueue:nil] retain];
    [delegate release];
    NSMutableArray *tasks = [NSMutableArray array];
    @autoreleasepool {
        for (unsigned index = 0; index < 6; ++index) {
            NSURLSessionDataTask *task = [session dataTaskWithRequest:request
                completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
                    if (atomic_fetch_add(&state->taskCompletions[index], 1) != 0 || data.length)
                        atomic_store(&state->badCompletion, true);
                    [state complete:error];
                }];
            [tasks addObject:task];
            [task resume];
            [task cancel];
            [task cancel];
        }
        [session invalidateAndCancel];
    }
    BOOL completed = YES;
    for (unsigned index = 0; index < 6; ++index) {
        if (!waitFor(state->completed, 3)) {
            completed = NO;
            break;
        }
    }
    BOOL invalidated = waitFor(state->invalidated, 3);
    // Permit any already accepted request to reply. A late successful response
    // must not deliver a second callback after the cancellation completion.
    dispatch_semaphore_signal(server.release);
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.15]];
    BOOL released = waitForRelease(state, NO);
    BOOL eachOnce = YES;
    for (unsigned index = 0; index < 6; ++index) {
        NSURLSessionTask *task = [tasks objectAtIndex:index];
        eachOnce &= atomic_load(&state->taskCompletions[index]) == 1 &&
            task.state == NSURLSessionTaskStateCompleted;
    }
    BOOL passed = completed && invalidated && released && eachOnce &&
        atomic_load(&state->completions) == 6 && atomic_load(&state->invalidations) == 1 &&
        !atomic_load(&state->badOrder) && !atomic_load(&state->badCompletion) && taskCount(session) == 0;
    printf("SESSION INVALIDATION immediateCancel=%d eachOnce=%d callbacks=%u invalidations=%u\n",
        passed, eachOnce, atomic_load(&state->completions), atomic_load(&state->invalidations));
    stopServer(&server);
    [session release];
    [state release];
    return passed;
}

int main(void)
{
    setvbuf(stdout, NULL, _IOLBF, 0);
    puts("SESSION INVALIDATION begin=1");
    @autoreleasepool {
        NSURLSession *probe = [NSURLSession sessionWithConfiguration:
            [NSURLSessionConfiguration ephemeralSessionConfiguration]];
        BOOL cancelAPI = [probe respondsToSelector:@selector(invalidateAndCancel)];
        printf("SESSION INVALIDATION cancelAPI=%d\n", cancelAPI);
        if (getenv("POMLET_SESSION_INVALIDATION_PAUSE")) {
            printf("SESSION INVALIDATION beforeCasesPause=45 pid=%d\n", getpid());
            sleep(45);
        }
        BOOL finish = checkFinish();
        BOOL cancel = cancelAPI && checkCancel();
        BOOL redirect = checkRedirect();
        BOOL immediate = cancelAPI && checkImmediateCancel();
        BOOL shared = cancelAPI && checkShared();
        if (cancelAPI) [probe invalidateAndCancel];
        return finish && cancel && redirect && immediate && shared ? 0 : 1;
    }
}
