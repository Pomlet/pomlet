// NSURLDownload loads in the current run loop's default mode, writes the body to its destination
// and reports progress to its delegate; a run loop waiting in that mode blocks until it does.
#import <Foundation/Foundation.h>
#include <arpa/inet.h>
#include <dispatch/dispatch.h>
#include <netinet/in.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>

static unsigned checks;
static void expect(BOOL value, const char *name) {
    if (!value) {
        fprintf(stderr, "FAIL %s\n", name);
        exit(1);
    }
    ++checks;
}

@interface Recorder : NSObject
@property (nonatomic, retain) NSMutableArray *events;
@property (nonatomic, copy) NSString *decidedPath;
@property (nonatomic, copy) NSString *suggestedFilename;
@property (nonatomic, copy) NSString *createdPath;
@property (nonatomic, retain) NSError *error;
@property (nonatomic) NSUInteger length;
@property (nonatomic) BOOL done;
@end

@implementation Recorder
- (instancetype) init {
    if ((self = [super init]))
        _events = [NSMutableArray new];
    return self;
}
- (void) downloadDidBegin: (NSURLDownload *) download {
    [self.events addObject: @"begin"];
}
- (void) download: (NSURLDownload *) download didReceiveResponse: (NSURLResponse *) response {
    [self.events addObject: @"response"];
}
- (void) download: (NSURLDownload *) download decideDestinationWithSuggestedFilename: (NSString *) filename {
    [self.events addObject: @"decide"];
    self.suggestedFilename = filename;
    if (self.decidedPath)
        [download setDestination: self.decidedPath allowOverwrite: YES];
}
- (void) download: (NSURLDownload *) download didCreateDestination: (NSString *) path {
    [self.events addObject: @"create"];
    self.createdPath = path;
}
- (void) download: (NSURLDownload *) download didReceiveDataOfLength: (NSUInteger) length {
    self.length += length;
}
- (void) downloadDidFinish: (NSURLDownload *) download {
    [self.events addObject: @"finish"];
    self.done = YES;
}
- (void) download: (NSURLDownload *) download didFailWithError: (NSError *) error {
    [self.events addObject: @"fail"];
    self.error = error;
    self.done = YES;
}
@end

static int listener;
static unsigned short port;

static void serve(unsigned count) {
    dispatch_async(dispatch_get_global_queue(0, 0), ^{
        for (unsigned i = 0; i < count; ++i) {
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

            const char *response = "HTTP/1.1 200 OK\r\nContent-Length: 5\r\nContent-Type: text/plain\r\n"
                                   "Connection: close\r\n\r\nhello";
            write(client, response, strlen(response));
            close(client);
        }
    });
}

static Recorder *download(NSString *destination, BOOL allowOverwrite, NSString *decidedPath, unsigned short toPort) {
    Recorder *recorder = [[Recorder new] autorelease];
    recorder.decidedPath = decidedPath;

    NSURL *url = [NSURL URLWithString: [NSString stringWithFormat: @"http://127.0.0.1:%d/file.txt", toPort]];
    NSURLDownload *download = [[NSURLDownload alloc] initWithRequest: [NSURLRequest requestWithURL: url]
                                                            delegate: recorder];
    expect([[[download request] URL] isEqual: url], "request returns the download's request");
    if (destination)
        [download setDestination: destination allowOverwrite: allowOverwrite];

    // The pattern of clients that wait for the download: each run returns after some source fired.
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow: 10];
    unsigned runs = 0;
    while (!recorder.done && [end timeIntervalSinceNow] > 0) {
        [[NSRunLoop currentRunLoop] runMode: NSDefaultRunLoopMode beforeDate: [NSDate distantFuture]];
        ++runs;
    }
    expect(runs < 1000, "the run loop waits for the download instead of returning at once");
    [download release];
    return recorder;
}

static NSString *contents(NSString *path) {
    return [NSString stringWithContentsOfFile: path encoding: NSUTF8StringEncoding error: NULL];
}

int main(void) {
    @autoreleasepool {
        listener = socket(AF_INET, SOCK_STREAM, 0);
        struct sockaddr_in address = { .sin_family = AF_INET, .sin_addr.s_addr = htonl(INADDR_LOOPBACK) };
        socklen_t length = sizeof(address);
        expect(bind(listener, (struct sockaddr *) &address, sizeof(address)) == 0 && listen(listener, 4) == 0 &&
              getsockname(listener, (struct sockaddr *) &address, &length) == 0, "local server");
        port = ntohs(address.sin_port);
        serve(3);

        NSString *directory = [NSTemporaryDirectory() stringByAppendingPathComponent:
                               [NSString stringWithFormat: @"URLDownload-%d", getpid()]];
        NSFileManager *manager = [NSFileManager defaultManager];
        expect([manager createDirectoryAtPath: directory withIntermediateDirectories: YES attributes: nil error: NULL],
              "scratch directory");

        NSString *path = [directory stringByAppendingPathComponent: @"file.txt"];
        Recorder *first = download(path, NO, nil, port);
        expect([first.events isEqual: (@[ @"begin", @"response", @"create", @"finish" ])],
              "a preset destination: begin, response, create, finish");
        expect([first.createdPath isEqual: path] && first.length == 5, "the body's length is reported");
        expect([contents(path) isEqual: @"hello"], "the body is written to the destination");

        Recorder *second = download(path, NO, nil, port);
        NSString *renamed = [directory stringByAppendingPathComponent: @"file-1.txt"];
        expect([second.createdPath isEqual: renamed] && [contents(renamed) isEqual: @"hello"],
              "an existing file is kept when overwriting is not allowed");

        NSString *decided = [directory stringByAppendingPathComponent: @"decided.txt"];
        Recorder *third = download(nil, NO, decided, port);
        expect([third.events isEqual: (@[ @"begin", @"response", @"decide", @"create", @"finish" ])],
              "without a destination the delegate decides it");
        expect([third.suggestedFilename isEqual: @"file.txt"], "the suggested filename comes from the URL");
        expect([contents(decided) isEqual: @"hello"], "the decided destination receives the body");

        close(listener);
        Recorder *failed = download([directory stringByAppendingPathComponent: @"failed.txt"], NO, nil, port);
        expect([[failed.events lastObject] isEqual: @"fail"] && ![failed.events containsObject: @"finish"],
              "a refused connection fails the download");
        expect(failed.error != nil, "the failure carries the connection's error");

        [manager removeItemAtPath: directory error: NULL];
    }
    printf("PASS URLDownload (%u checks)\n", checks);
    return 0;
}
