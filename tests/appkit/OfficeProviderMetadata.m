#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include <dlfcn.h>
#include <dispatch/dispatch.h>
#include <stdio.h>

@protocol OfficeMetadataSerializer
- (id)responseObjectForResponse:(NSHTTPURLResponse *)response data:(NSData *)data context:(id)context error:(NSError **)error;
- (NSURL *)authorizationEndpoint;
- (NSURL *)tokenEndpoint;
@end

static BOOL check(id<OfficeMetadataSerializer> serializer, NSHTTPURLResponse *response,
                  NSData *data, BOOL expectedSuccess)
{
    NSError *error = nil;
    id<OfficeMetadataSerializer> result = [serializer responseObjectForResponse:response data:data context:nil error:&error];
    BOOL endpoints = result && [result authorizationEndpoint] != nil && [result tokenEndpoint] != nil;
    BOOL pass = expectedSuccess ? result != nil && error == nil && endpoints : result == nil && error != nil;
    printf("OFFICE METADATA expectedSuccess=%d result=%d endpoints=%d error=%ld pass=%d\n",
           expectedSuccess, result != nil, endpoints, (long)[error code], pass);
    return pass;
}

int main(void)
{
    @autoreleasepool {
        puts("OFFICE METADATA loading installed Word 16.113.4 parser");
        fflush(stdout);
        void *library = dlopen("/Applications/Microsoft Word 16.113.4.app/Contents/Frameworks/mso30.framework/Versions/A/mso30", RTLD_LAZY | RTLD_GLOBAL);
        if (library == NULL) {
            printf("OFFICE METADATA library load failed: %s\n", dlerror());
            return 2;
        }

        Class type = NSClassFromString(@"MSAIMSIDAADOpenIdConfigurationInfoResponseSerializer");
        if (!type) {
            puts("OFFICE METADATA serializer class missing");
            return 3;
        }

        @try {
            id<OfficeMetadataSerializer> serializer = [[[type alloc] init] autorelease];
            NSURL *url = [NSURL URLWithString:@"https://example.invalid/.well-known/openid-configuration"];
            NSHTTPURLResponse *response = [[[NSHTTPURLResponse alloc] initWithURL:url statusCode:200 HTTPVersion:@"HTTP/1.1"
                headerFields:@{@"Content-Type": @"application/json"}] autorelease];
            NSDictionary *metadata = @{
                @"authorization_endpoint": @"https://example.invalid/authorize",
                @"token_endpoint": @"https://example.invalid/token",
                @"issuer": @"https://example.invalid/issuer",
                @"end_session_endpoint": @"https://example.invalid/logout"
            };
            NSData *data = [NSJSONSerialization dataWithJSONObject:metadata options:0 error:NULL];
            BOOL valid = check(serializer, response, data, YES);
            NSURLRequest *request = [NSURLRequest requestWithURL:[NSURL URLWithString:@"https://login.microsoftonline.com/common/v2.0/.well-known/openid-configuration"]
                cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:15];
            __block NSURLResponse *publicResponse = nil;
            __block NSError *networkError = nil;
            __block NSData *publicData = nil;
            dispatch_semaphore_t completed = dispatch_semaphore_create(0);
            NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
                publicData = [data retain];
                publicResponse = [response retain];
                networkError = [error retain];
                dispatch_semaphore_signal(completed);
            }];
            [task resume];
            BOOL received = dispatch_semaphore_wait(completed, dispatch_time(DISPATCH_TIME_NOW, 30 * NSEC_PER_SEC)) == 0;
            if (!received) {
                [task cancel];
                puts("OFFICE METADATA public discovery timed out");
                return 4;
            }
            dispatch_release(completed);
            printf("OFFICE METADATA public discovery status=%ld bytes=%lu error=%ld\n",
                   (long)[(NSHTTPURLResponse *)publicResponse statusCode], (unsigned long)[publicData length], (long)[networkError code]);
            BOOL publicValid = [(NSHTTPURLResponse *)publicResponse statusCode] == 200 && publicData.length > 0 && !networkError && check(serializer, (NSHTTPURLResponse *)publicResponse, publicData, YES);
            [publicData release];
            [publicResponse release];
            [networkError release];
            BOOL missing = check(serializer, response, [@"{}" dataUsingEncoding:NSUTF8StringEncoding], NO);
            BOOL malformed = check(serializer, response, [@"{" dataUsingEncoding:NSUTF8StringEncoding], NO);
            return valid && publicValid && missing && malformed ? 0 : 4;
        } @catch (NSException *exception) {
            printf("OFFICE METADATA exception class=%s\n", class_getName([exception class]));
            return 5;
        }
    }
}
