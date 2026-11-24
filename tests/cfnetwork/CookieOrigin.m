#import <Foundation/Foundation.h>
#include <assert.h>
#include <stdio.h>

int main(void) {
    @autoreleasepool {
        NSURL *origin = [NSURL URLWithString:@"https://example.invalid/document"];
        NSMutableDictionary *properties = [NSMutableDictionary dictionaryWithDictionary:@{
            NSHTTPCookieName: @"fixture", NSHTTPCookieValue: @"sample",
            NSHTTPCookiePath: @"/", NSHTTPCookieOriginURL: origin
        }];
        NSHTTPCookie *cookie = [NSHTTPCookie cookieWithProperties:properties];
        assert([cookie.domain isEqual:@"example.invalid"]);

        properties[NSHTTPCookieOriginURL] = @"https://other.invalid/";
        assert([cookie.domain isEqual:@"example.invalid"]);
        cookie = [NSHTTPCookie cookieWithProperties:properties];
        assert([cookie.domain isEqual:@"other.invalid"]);

        properties[NSHTTPCookieDomain] = @"explicit.invalid";
        cookie = [NSHTTPCookie cookieWithProperties:properties];
        assert([cookie.domain isEqual:@"explicit.invalid"]);
        properties[NSHTTPCookieDomain] = @42;
        assert([NSHTTPCookie cookieWithProperties:properties] == nil);

        [properties removeObjectForKey:NSHTTPCookieDomain];
        [properties removeObjectForKey:NSHTTPCookieOriginURL];
        assert([NSHTTPCookie cookieWithProperties:properties] == nil);
        properties[NSHTTPCookieOriginURL] = @42;
        assert([NSHTTPCookie cookieWithProperties:properties] == nil);
        properties[NSHTTPCookieOriginURL] = @"/relative/path";
        assert([NSHTTPCookie cookieWithProperties:properties] == nil);

        NSArray *cookies = [NSHTTPCookie cookiesWithResponseHeaderFields:@{
            @"Set-Cookie": @"fixture=sample; Path=/; Secure; HttpOnly"
        } forURL:origin];
        assert(cookies.count == 1);
        assert([[[cookies objectAtIndex:0] domain] isEqual:@"example.invalid"]);
        puts("COOKIE ORIGIN PASS URL/string origins, explicit domain, invalid origins, valueless attributes");
    }
    return 0;
}
