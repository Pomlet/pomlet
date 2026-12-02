#import <Foundation/Foundation.h>
#import <dispatch/dispatch.h>
#import <objc/runtime.h>
#include <stdio.h>

// Control only the transport boundary: exercise the real task and queue code
// with deterministic success/error callbacks and no external service.
static void deliver(id receiver, SEL selector, NSURLRequest *request, NSOperationQueue *queue,
                    void (^completion)(NSURLResponse *, NSData *, NSError *)) {
    BOOL success = [request.URL.host isEqualToString:@"success"];
    NSData *data = success ? [@"pomlet" dataUsingEncoding:NSUTF8StringEncoding] : nil;
    NSURLResponse *response = success ? [[[NSURLResponse alloc] initWithURL:request.URL MIMEType:@"text/plain"
        expectedContentLength:data.length textEncodingName:nil] autorelease] : nil;
    NSError *error = success ? nil : [NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorUnsupportedURL userInfo:nil];
    [queue addOperationWithBlock:^{ completion(response, data, error); }];
}

static BOOL checkRequest(NSURLSession *session, NSURL *url, BOOL expectSuccess) {
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    __block BOOL valid = NO;
    __block NSURLSessionDataTask *task = nil;
    task = [session dataTaskWithURL:url completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        @autoreleasepool {
            BOOL responseValid = response ? [[task.response URL] isEqual:response.URL] : task.response == nil;
            BOOL errorValid = error ? task.error.code == error.code && [task.error.domain isEqual:error.domain] : task.error == nil;
            BOOL payloadValid = expectSuccess ? data.length == 5 && error == nil && response != nil : error != nil;
            BOOL expectedValid = task.countOfBytesExpectedToReceive == (response ? response.expectedContentLength : NSURLSessionTransferSizeUnknown);
            valid = payloadValid && responseValid && errorValid && expectedValid &&
                task.state == NSURLSessionTaskStateCompleted && task.countOfBytesReceived == data.length;

            printf("Task metadata: successCase=%d payload=%d response=%d error=%d bytes=%d expected=%d state=%d\n",
                   expectSuccess, payloadValid, responseValid, errorValid,
                   task.countOfBytesReceived == data.length, expectedValid, task.state == NSURLSessionTaskStateCompleted);
            dispatch_semaphore_signal(done);
        }
    }];

    [task resume];
    if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC))) {
        puts("Task callback timed out");
        return NO;
    }

    dispatch_release(done);
    return valid;
}

int main(void) {
    @autoreleasepool {
        Method method = class_getClassMethod([NSURLConnection class], @selector(sendAsynchronousRequest:queue:completionHandler:));
        if (!method) return 2;
        IMP original = method_setImplementation(method, (IMP)deliver);

        NSURL *url = [NSURL URLWithString:@"pomlet-task://success/"];
        NSURLSession *session = [NSURLSession sharedSession];
        NSURLSessionDataTask *first = [session dataTaskWithURL:url];
        NSURLSessionDataTask *second = [session dataTaskWithURL:url];
        BOOL identifiers = first.taskIdentifier != 0 && second.taskIdentifier != 0 && first.taskIdentifier != second.taskIdentifier;
        printf("Task identifiers nonzero and distinct: %d\n", identifiers);

        BOOL success = checkRequest(session, url, YES);
        BOOL failure = checkRequest(session, [NSURL URLWithString:@"pomlet-task://failure/"], NO);

        method_setImplementation(method, original);
        return identifiers && success && failure ? 0 : 2;
    }
}
