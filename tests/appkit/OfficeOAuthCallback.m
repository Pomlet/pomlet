#import <Foundation/Foundation.h>
#include <stdio.h>

@interface NSObject (OfficeOAuthCallbackFixture)
+ (id)shouldNavigate:(NSURL *)endURI targetUri:(NSString *)target;
- (BOOL)isFinalUriReached;
- (BOOL)shouldCancelNavigation;
@end

int main(void)
{
    @autoreleasepool {
        NSBundle *bundle = [NSBundle bundleWithPath:
            @"/Applications/Microsoft Word 16.113.4.app/Contents/Frameworks/mso30.framework"];
        Class classifier = [bundle load] ? NSClassFromString(@"MSAINavigateAction") : Nil;
        if (!classifier || ![classifier respondsToSelector:@selector(shouldNavigate:targetUri:)]) {
            puts("OFFICE OAUTH CALLBACK classifier=0");
            return 1;
        }

        // These are constants owned by this fixture. No network request or
        // account storage is used, and no live callback URL is inspected.
        NSString *callback = @"https://login.microsoftonline.com/common/oauth2/nativeclient";
        NSURL *endURI = [NSURL URLWithString:callback];
        NSArray *targets = @[
            [callback stringByAppendingString:@"?code=owned-fixture-only&state=owned-state"],
            [callback stringByAppendingString:@"?error=access_denied&state=owned-state"],
            @"https://login.microsoftonline.com/common/oauth2/authorize",
            @"https://example.invalid/common/oauth2/nativeclient?code=owned-fixture-only",
        ];
        BOOL matched = YES, ordinaryAllowed = YES;
        for (NSUInteger index = 0; index < targets.count; ++index) {
            id action = [classifier shouldNavigate:endURI targetUri:[targets objectAtIndex:index]];
            if (index < 2)
                matched &= action && [action isFinalUriReached] && [action shouldCancelNavigation];
            else
                ordinaryAllowed &= action && ![action isFinalUriReached] && ![action shouldCancelNavigation];
        }
        printf("OFFICE OAUTH CALLBACK matched=%d ordinaryAllowed=%d\n", matched, ordinaryAllowed);
        return matched && ordinaryAllowed ? 0 : 2;
    }
}
