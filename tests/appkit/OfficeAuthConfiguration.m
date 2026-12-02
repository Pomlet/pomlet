#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <stdio.h>
#include <unistd.h>

@protocol OfficeAuthConfiguration
- (id)initWithClientId:(id)client redirectUri:(NSString *)redirect defaultSignInResource:(NSString *)resource capabilities:(id)capabilities allowSameRealmAccount:(BOOL)allow;
- (id)initWithClientId:(id)client redirectUri:(NSString *)redirect defaultSignInScope:(NSString *)scope;
- (id)clientId;
- (id)redirectUri;
- (id)defaultSignInResource;
- (id)defaultSignInScope;
- (BOOL)allowSameRealmAccount;
@end

// Synthetic configuration only: never start authentication or open a cache.
int main(void) {
    alarm(15);
    @autoreleasepool {
        void *library = dlopen("/Applications/Microsoft Word 16.113.4.app/Contents/Frameworks/mso30.framework/Versions/A/mso30", RTLD_LAZY | RTLD_GLOBAL);
        if (!library) return 2;

        NSUUID *client = [NSUUID UUID];
        NSString *redirect = @"pomlet-test://callback";
        NSString *scope = @"https://example.invalid/.default";
        Class aadType = NSClassFromString(@"MALAadConfiguration");
        Class msaType = NSClassFromString(@"MALMsaConfiguration");
        Class authType = NSClassFromString(@"MALAuthConfiguration");
        if (!aadType || !msaType || !authType) return 3;

        id<OfficeAuthConfiguration> aad = [[aadType alloc] initWithClientId:client redirectUri:redirect defaultSignInResource:scope capabilities:nil allowSameRealmAccount:YES];
        id<OfficeAuthConfiguration> msa = [[msaType alloc] initWithClientId:client.UUIDString redirectUri:redirect defaultSignInScope:scope];
        id<OfficeAuthConfiguration> auth = [[authType alloc] initWithClientId:client.UUIDString redirectUri:redirect defaultSignInScope:scope];

        BOOL aadValid = aad && [[aad clientId] isEqual:client] &&
            [[aad redirectUri] isEqual:redirect] &&
            [[aad defaultSignInResource] isEqual:scope] && [aad allowSameRealmAccount];
        BOOL msaValid = msa && [[msa clientId] isEqual:client.UUIDString] &&
            [[msa redirectUri] isEqual:redirect] && [[msa defaultSignInScope] isEqual:scope];
        BOOL authValid = auth && [[auth clientId] isEqual:client.UUIDString] &&
            [[auth redirectUri] isEqual:redirect] && [[auth defaultSignInScope] isEqual:scope];

        printf("Office auth configuration: aad=%d msa=%d auth=%d\n", aadValid, msaValid, authValid);
        [aad release];
        [msa release];
        [auth release];

        return aadValid && msaValid && authValid ? 0 : 1;
    }
}
