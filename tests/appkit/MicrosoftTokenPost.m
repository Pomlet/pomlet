#import <Foundation/Foundation.h>
#include <dispatch/dispatch.h>
#include <stdio.h>

int main(void)
{
    @autoreleasepool {
        NSURLSession *session = [NSURLSession sessionWithConfiguration:
            [NSURLSessionConfiguration ephemeralSessionConfiguration]];
        BOOL passed = session != nil;
        NSArray *endpoints = @[
            @"https://login.microsoftonline.com/common/oauth2/v2.0/token",
            @"https://login.live.com/oauth20_token.srf"
        ];
        for (NSUInteger index = 0; index < endpoints.count; ++index) {
            // These manufactured values cannot authenticate an account. No
            // browser session, cookie or stored credential is supplied.
            NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:
                [NSURL URLWithString:endpoints[index]]
                cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:15];
            request.HTTPMethod = @"POST";
            request.HTTPShouldHandleCookies = NO;
            [request setValue:@"application/x-www-form-urlencoded" forHTTPHeaderField:@"Content-Type"];
            request.HTTPBody = [@"grant_type=authorization_code&client_id=00000000-0000-4000-8000-000000000001&code=pomlet-owned-invalid-code&redirect_uri=msauth.com.microsoft.Word%3A%2F%2Fauth"
                dataUsingEncoding:NSUTF8StringEncoding];
            dispatch_semaphore_t completed = dispatch_semaphore_create(0);
            __block NSData *body = nil;
            __block NSURLResponse *response = nil;
            __block NSError *error = nil;
            NSURLSessionDataTask *task = [session dataTaskWithRequest:request
                completionHandler:^(NSData *data, NSURLResponse *value, NSError *failure) {
                    body = [data retain];
                    response = [value retain];
                    error = [failure retain];
                    dispatch_semaphore_signal(completed);
                }];
            [task resume];
            BOOL finished = dispatch_semaphore_wait(completed,
                dispatch_time(DISPATCH_TIME_NOW, 25 * NSEC_PER_SEC)) == 0;
            if (!finished) {
                [task cancel];
                puts("MICROSOFT TOKEN POST timedOut=1");
                [session invalidateAndCancel];
                return 1;
            }
            NSInteger status = [response isKindOfClass:[NSHTTPURLResponse class]] ?
                [(NSHTTPURLResponse *)response statusCode] : 0;
            id json = body ? [NSJSONSerialization JSONObjectWithData:body options:0 error:NULL] : nil;
            BOOL oauthError = [json isKindOfClass:[NSDictionary class]] &&
                [[json objectForKey:@"error"] isKindOfClass:[NSString class]];
            BOOL valid = !error && status >= 400 && status < 500 && oauthError;
            printf("MICROSOFT TOKEN POST endpoint=%lu completed=%d status=%ld transportError=%ld oauthError=%d pass=%d\n",
                (unsigned long)index, finished, (long)status, (long)error.code, oauthError, valid);
            passed &= valid;
            [body release];
            [response release];
            [error release];
            dispatch_release(completed);
        }
        [session invalidateAndCancel];
        return passed ? 0 : 1;
    }
}
