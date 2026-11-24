#import <Foundation/Foundation.h>
#import <AuthenticationServices/ASAuthorizationSingleSignOnProvider.h>
#include <assert.h>
#include <dlfcn.h>
#include <stdio.h>

int main(int argc, char **argv)
{
    @autoreleasepool {
        assert(argc == 2 && dlopen(argv[1], RTLD_NOW | RTLD_GLOBAL));
        Class type = NSClassFromString(@"ASAuthorizationSingleSignOnProvider");
        BOOL factory = [type respondsToSelector:@selector(authorizationProviderWithIdentityProviderURL:)];
        if (!factory) {
            puts("SINGLE SIGN ON factory=0");
            return 1;
        }
        NSURL *url = [NSURL URLWithString:@"https://sso.example.invalid/"];
        ASAuthorizationSingleSignOnProvider *provider = [type authorizationProviderWithIdentityProviderURL:url];
        assert(provider && [provider.url isEqual:url]);
        assert(!provider.canPerformAuthorization);
        // Independent providers must retain their own identity-provider URLs.
        NSURL *other = [NSURL URLWithString:@"https://other.example.invalid/"];
        ASAuthorizationSingleSignOnProvider *second = [type authorizationProviderWithIdentityProviderURL:other];
        assert(second && second != provider && [second.url isEqual:other]);
        assert([provider.url isEqual:url]);
        puts("SINGLE SIGN ON factory=1 urlOwnership=1 unavailable=1");
    }
    return 0;
}
