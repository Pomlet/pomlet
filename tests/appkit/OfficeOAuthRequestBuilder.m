#import <Foundation/Foundation.h>
#include <stdio.h>

@interface NSObject (OwnedOfficeRequestBuilder)
- (NSURL *)startURLWithEndpoint:(NSURL *)endpoint authority:(id)authority query:(NSDictionary *)query context:(id)context;
- (NSURLRequest *)serializeWithRequest:(NSURLRequest *)request parameters:(NSDictionary *)parameters headers:(NSDictionary *)headers;
@end

@interface OwnedRequestAuthority : NSObject
@end
@implementation OwnedRequestAuthority
- (NSURL *)networkUrlWithContext:(id)context {
    return [NSURL URLWithString:@"https://alias.owned.invalid/"];
}
@end

// Independent verification of the fixture's OWN public query constants. Using
// NSURLComponents to verify its own serialization would mask parsing failures.
static NSDictionary *ownedParameters(NSString *query) {
    if (!query) return nil;
    NSMutableDictionary *result = [NSMutableDictionary dictionary];
    for (NSString *pair in [query componentsSeparatedByString:@"&"]) {
        NSRange equal = [pair rangeOfString:@"="];
        if (equal.location == NSNotFound) return nil;
        NSString *key = [[pair substringToIndex:equal.location] stringByRemovingPercentEncoding];
        NSString *value = [[[pair substringFromIndex:equal.location + 1]
            stringByReplacingOccurrencesOfString:@"+" withString:@" "] stringByRemovingPercentEncoding];
        if (!key || !value || [result objectForKey:key]) return nil;
        [result setObject:value forKey:key];
    }
    return result;
}

static NSDictionary *ownedQuery(NSURL *url) {
    NSString *text = url.absoluteString;
    NSRange question = [text rangeOfString:@"?"];
    if (!text || question.location == NSNotFound) return nil;
    NSString *query = [text substringFromIndex:question.location + 1];
    NSRange fragment = [query rangeOfString:@"#"];
    return ownedParameters(fragment.location == NSNotFound ? query :
        [query substringToIndex:fragment.location]);
}

int main(void) {
    @autoreleasepool {
        NSBundle *office = [NSBundle bundleWithPath:
            @"/Applications/Microsoft Word 16.113.4.app/Contents/Frameworks/mso30.framework"];
        if (![office load]) return 2;
        Class factoryClass = NSClassFromString(@"MSAIMSIDWebviewFactory");
        Class serializerClass = NSClassFromString(@"MSAIMSIDUrlRequestSerializer");
        if (!factoryClass || !serializerClass) return 2;

        NSString *redirect = @"msauth.com.microsoft.Word://auth";
        NSString *state = @"owned-fixture-only";
        NSDictionary *parameters = @{@"redirect_uri": redirect, @"state": state, @"scope": @"owned scope"};
        BOOL factory = NO, serializer = NO, post = NO, authority = NO, fragment = NO;
        BOOL factoryException = NO, serializerException = NO;
        BOOL api = [NSURLComponents instancesRespondToSelector:@selector(setPercentEncodedQuery:)] &&
            [NSURLComponents instancesRespondToSelector:@selector(percentEncodedQuery)] &&
            [NSURLComponents instancesRespondToSelector:@selector(setHost:)];

        @try {
            id builder = [[[factoryClass alloc] init] autorelease];
            NSURL *url = [builder startURLWithEndpoint:
                [NSURL URLWithString:@"https://base.owned.invalid/authorize#owned-fragment"]
                authority:[[[OwnedRequestAuthority alloc] init] autorelease]
                query:parameters context:nil];
            NSDictionary *query = ownedQuery(url);
            authority = [url.host isEqualToString:@"alias.owned.invalid"];
            fragment = [url.fragment isEqualToString:@"owned-fragment"];
            factory = [query isEqualToDictionary:parameters] && [url.path isEqualToString:@"/authorize"];
        } @catch (NSException *exception) {
            factoryException = YES;
        }

        @try {
            id builder = [[[serializerClass alloc] init] autorelease];
            NSURLRequest *original = [NSURLRequest requestWithURL:
                [NSURL URLWithString:@"https://base.owned.invalid/token?existing=owned-existing"]];
            NSURLRequest *request = [builder serializeWithRequest:original parameters:parameters
                headers:@{@"X-Owned-Fixture": @"1"}];
            NSMutableDictionary *expected = [NSMutableDictionary dictionaryWithDictionary:parameters];
            [expected setObject:@"owned-existing" forKey:@"existing"];
            serializer = [ownedQuery(request.URL) isEqualToDictionary:expected] &&
                [[request valueForHTTPHeaderField:@"X-Owned-Fixture"] isEqualToString:@"1"] &&
                [request.HTTPMethod isEqualToString:@"GET"] && request.HTTPBody == nil;

            NSMutableURLRequest *token = [original mutableCopy];
            token.HTTPMethod = @"POST";
            NSDictionary *body = @{@"code": @"owned+code/=", @"redirect_uri": redirect,
                @"code_verifier": @"owned verifier&value"};
            NSURLRequest *serialized = [builder serializeWithRequest:token parameters:body
                headers:@{@"X-Owned-Fixture": @"1"}];
            NSString *form = [[[NSString alloc] initWithData:serialized.HTTPBody
                encoding:NSUTF8StringEncoding] autorelease];
            post = [ownedParameters(form) isEqualToDictionary:body] &&
                [serialized.URL isEqual:original.URL] &&
                [serialized.HTTPMethod isEqualToString:@"POST"] &&
                [[serialized valueForHTTPHeaderField:@"Content-Type"]
                    isEqualToString:@"application/x-www-form-urlencoded"];
            [token release];
        } @catch (NSException *exception) {
            serializerException = YES;
        }

        printf("OFFICE OAUTH REQUEST componentsAPI=%d factory=%d serializer=%d post=%d authority=%d fragment=%d factoryException=%d serializerException=%d\n",
            api, factory, serializer, post, authority, fragment, factoryException, serializerException);
        return api && factory && serializer && post && authority && fragment ? 0 : 1;
    }
}
