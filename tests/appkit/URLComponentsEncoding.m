#import <Foundation/Foundation.h>
#include <stdio.h>

int main(void)
{
    @autoreleasepool {
        NSURLComponents *c = [NSURLComponents componentsWithString:
            @"https://old.invalid:8443/path%20part?old=%2526#fragment?literal=1"];
        BOOL api = [c respondsToSelector:@selector(setPercentEncodedQuery:)] &&
            [c respondsToSelector:@selector(setHost:)] && [c respondsToSelector:@selector(copyWithZone:)];
        if (!api) {
            puts("URL COMPONENTS api=0");
            return 1;
        }
        NSString *query = @"redirect_uri=msauth.com.microsoft.Word%3A%2F%2Fauth&state=a%2Bb%2526&empty=&flag&dup=1&dup=2";
        c.percentEncodedQuery = query;
        c.host = @"new.invalid";
        BOOL encoded = [c.percentEncodedQuery isEqual:query] && [c.string isEqual:
            [NSString stringWithFormat:@"https://new.invalid:8443/path%%20part?%@#fragment?literal=1", query]];
        NSArray *items = c.queryItems;
        BOOL parsed = items.count == 6 && [[items[0] name] isEqual:@"redirect_uri"] &&
            [[items[0] value] isEqual:@"msauth.com.microsoft.Word://auth"] &&
            [[items[1] value] isEqual:@"a+b%26"] && [[items[2] value] isEqual:@""] &&
            [items[3] value] == nil && [[items[4] name] isEqual:[items[5] name]];

        NSURLComponents *copy = [c copy];
        copy.scheme = @"custom";
        copy.host = @"copied.invalid";
        BOOL copying = [c.scheme isEqual:@"https"] && [c.host isEqual:@"new.invalid"] &&
            [copy.string hasPrefix:@"custom://copied.invalid:8443/"];
        [copy release];

        c.queryItems = @[[NSURLQueryItem queryItemWithName:@"a&b" value:@"c=d+e%f #g"],
                         [NSURLQueryItem queryItemWithName:@"flag" value:nil]];
        BOOL escaped = [c.percentEncodedQuery isEqual:@"a%26b=c%3Dd+e%25f%20%23g&flag"] &&
            [[[c.queryItems objectAtIndex:0] value] isEqual:@"c=d+e%f #g"];
        c.queryItems = @[];
        BOOL empty = c.queryItems != nil && c.queryItems.count == 0 &&
            [c.string isEqual:@"https://new.invalid:8443/path%20part?#fragment?literal=1"];
        c.queryItems = nil;
        empty &= c.queryItems == nil && [c.string isEqual:@"https://new.invalid:8443/path%20part#fragment?literal=1"];

        c.query = @"a+b&x=%26#tail";
        BOOL decoded = [c.query isEqual:@"a+b&x=%26#tail"] &&
            [c.percentEncodedQuery isEqual:@"a+b&x=%2526%23tail"];
        NSURLComponents *relative = [NSURLComponents componentsWithString:@"../relative#fragment?not-query"];
        relative.percentEncodedQuery = @"q=owned";
        BOOL relativeRange = [relative.string isEqual:@"../relative?q=owned#fragment?not-query"];
        NSURLComponents *opaque = [NSURLComponents componentsWithString:@"urn:example:owned#fragment"];
        opaque.percentEncodedQuery = @"q=owned%26value";
        BOOL opaqueRange = [opaque.string isEqual:@"urn:example:owned?q=owned%26value#fragment"];
        NSURLComponents *created = [[[NSURLComponents alloc] init] autorelease];
        created.host = @"new.invalid";
        created.scheme = @"https";
        BOOL createdRange = [created.string isEqual:@"https://new.invalid"];
        created.host = nil;
        BOOL removedHost = [created.string isEqual:@"https:"];
        BOOL ranges = relativeRange && opaqueRange && createdRange && removedHost;

        BOOL rejected = NO;
        @try { c.percentEncodedQuery = @"bad=%2G"; }
        @catch (NSException *e) { rejected = [e.name isEqual:NSInvalidArgumentException]; }
        rejected &= [c.query isEqual:@"a+b&x=%26#tail"];
        printf("URL COMPONENTS encoded=%d parsed=%d copy=%d escaped=%d empty=%d decoded=%d ranges=%d rejected=%d\n",
            encoded, parsed, copying, escaped, empty, decoded, ranges, rejected);
        printf("URL COMPONENT RANGES relative=%d opaque=%d created=%d removedHost=%d\n",
            relativeRange, opaqueRange, createdRange, removedHost);
        return encoded && parsed && copying && escaped && empty && decoded && ranges && rejected ? 0 : 1;
    }
}
