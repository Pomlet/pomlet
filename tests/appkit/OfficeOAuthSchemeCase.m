#import <Foundation/Foundation.h>
#include <stdio.h>

@interface NSObject (OwnedOAuthSchemeCase)
+ (id)shouldNavigate:(NSURL *)endURI targetUri:(NSString *)target;
- (BOOL)isFinalUriReached;
- (BOOL)shouldCancelNavigation;
@end

int main(void) {
    @autoreleasepool {
        NSBundle *office = [NSBundle bundleWithPath:
            @"/Applications/Microsoft Word 16.113.4.app/Contents/Frameworks/mso30.framework"];
        Class classifier = [office load] ? NSClassFromString(@"MSAINavigateAction") : Nil;
        if (!classifier) return 2;

        // Every URI is synthetic. Only the scheme's ASCII case changes.
        NSArray *schemes = @[@"msauth.com.microsoft.Word", @"msauth.com.microsoft.word"];
        BOOL matches[4] = { NO, NO, NO, NO };
        BOOL passed = YES;
        for (NSUInteger end = 0; end < 2; ++end) {
            NSURL *endURI = [NSURL URLWithString:[NSString stringWithFormat:@"%@://auth", schemes[end]]];
            for (NSUInteger target = 0; target < 2; ++target) {
                NSString *uri = [NSString stringWithFormat:
                    @"%@://auth?code=owned-code&state=owned-state", schemes[target]];
                id decision = [classifier shouldNavigate:endURI targetUri:uri];
                BOOL matched = decision && [decision isFinalUriReached] && [decision shouldCancelNavigation];
                matches[end * 2 + target] = matched;
                passed &= matched;
            }
        }
        printf("OFFICE OAUTH SCHEME CASE upperUpper=%d upperLower=%d lowerUpper=%d lowerLower=%d\n",
            matches[0], matches[1], matches[2], matches[3]);
        return passed ? 0 : 1;
    }
}
