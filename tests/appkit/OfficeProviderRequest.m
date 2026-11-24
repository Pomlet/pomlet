#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <dispatch/dispatch.h>
#include <stdio.h>

@protocol OfficeProviderRequest <NSObject>
- (void)setUrlRequest:(NSURLRequest *)request;
- (void)setResponseSerializer:(id)serializer;
- (void)setRequestTimeoutInterval:(NSTimeInterval)timeout;
- (void)sendWithBlock:(void (^)(id result, NSError *error))completion;
@end

@protocol OfficeProviderResult
- (NSURL *)authorizationEndpoint;
- (NSURL *)tokenEndpoint;
@end

int main(void)
{
    @autoreleasepool {
        if (!dlopen("/Applications/Microsoft Word 16.113.4.app/Contents/Frameworks/mso30.framework/Versions/A/mso30", RTLD_LAZY | RTLD_GLOBAL))
            return 2;

        Class requestType = NSClassFromString(@"MSAIMSIDHttpRequest");
        Class serializerType = NSClassFromString(@"MSAIMSIDAADOpenIdConfigurationInfoResponseSerializer");
        if (!requestType || !serializerType)
            return 3;

        @try {
            id<OfficeProviderRequest> request = [[[requestType alloc] init] autorelease];
            id serializer = [[[serializerType alloc] init] autorelease];
            [request setResponseSerializer:serializer];
            [request setRequestTimeoutInterval:15];
            [request setUrlRequest:[NSURLRequest requestWithURL:
                [NSURL URLWithString:@"https://login.microsoftonline.com/common/v2.0/.well-known/openid-configuration"]
                cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:15]];
            dispatch_semaphore_t completed = dispatch_semaphore_create(0);
            __block id<OfficeProviderResult> result = nil;
            __block NSError *error = nil;
            [request sendWithBlock:^(id value, NSError *failure) {
                result = [value retain];
                error = [failure retain];
                dispatch_semaphore_signal(completed);
            }];
            if (dispatch_semaphore_wait(completed, dispatch_time(DISPATCH_TIME_NOW, 25 * NSEC_PER_SEC))) {
                puts("OFFICE PROVIDER request completion timed out");
                return 1;
            }

            BOOL endpoints = result && [result authorizationEndpoint] != nil && [result tokenEndpoint] != nil;
            BOOL valid = endpoints && error == nil;
            printf("OFFICE PROVIDER result=%d endpoints=%d error=%ld pass=%d\n",
                result != nil, endpoints, (long)error.code, valid);
            [(id)result release];
            [error release];
            dispatch_release(completed);
            return valid ? 0 : 1;
        } @catch (NSException *exception) {
            printf("OFFICE PROVIDER exception=%s\n", [[exception name] UTF8String]);
            return 4;
        }
    }
}
