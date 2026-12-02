#import <Foundation/Foundation.h>
#include <signal.h>
#include <stdio.h>
#include <unistd.h>

static void timedOut(int signalNumber) {
    _exit(124);
}

int main(int argc, char **argv) {
    if (argc != 3) return 2;
    signal(SIGALRM, timedOut);

    @autoreleasepool {
        NSMutableData *expected = [NSMutableData data];
        NSData *pattern = [@"pomlet compressed response\n" dataUsingEncoding:NSUTF8StringEncoding];
        for (unsigned i = 0; i < 1024; i++) [expected appendData:pattern];

        struct { const char *name; BOOL success; BOOL empty; } cases[] = {
            {"identity", YES, NO}, {"gzip", YES, NO},
            {"deflate", YES, NO}, {"gzip-bytewise", YES, NO},
            {"gzip-empty", YES, YES}, {"gzip-members", YES, NO},
            {"gzip-invalid", NO, NO}, {"gzip-truncated", NO, NO},
            {"unknown", NO, NO},
        };
        unsigned failures = 0;
        for (unsigned i = 0; i < sizeof(cases) / sizeof(cases[0]); i++) {
            NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:@"http://%s:%s/%s", argv[1], argv[2], cases[i].name]];
            NSURLRequest *request = [NSURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:5];
            NSURLResponse *response = nil;
            NSError *error = nil;
            alarm(10);
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
            NSData *data = [NSURLConnection sendSynchronousRequest:request returningResponse:&response error:&error];
#pragma clang diagnostic pop
            alarm(0);

            NSInteger status = [response isKindOfClass:[NSHTTPURLResponse class]] ? [(NSHTTPURLResponse *)response statusCode] : 0;
            BOOL payload = cases[i].empty ? data.length == 0 : [data isEqualToData:expected];
            BOOL decodeError = [error.domain isEqual:NSURLErrorDomain] && error.code == NSURLErrorCannotDecodeRawData;
            BOOL passed = status == 200 && (cases[i].success ? error == nil && payload : decodeError);
            printf("%s: pass=%d status=%ld bytes=%lu error=%ld\n", cases[i].name, passed,
                   (long)status, (unsigned long)data.length, (long)error.code);
            fflush(stdout);
            failures += !passed;
        }
        return failures ? 2 : 0;
    }
}
