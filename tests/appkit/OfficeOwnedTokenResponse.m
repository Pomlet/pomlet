#import <Foundation/Foundation.h>
#include <stdio.h>

@interface NSObject (OwnedTokenResponseAPI)
- (id)initWithJSONDictionary:(NSDictionary *)dictionary error:(NSError **)error;
- (NSString *)accessToken;
- (id)idTokenObj;
- (NSDate *)expiryDate;
- (NSString *)accountIdentifier;
- (NSDictionary *)jsonDictionary;
@end

static NSString *ownedBase64URL(NSDictionary *dictionary)
{
    NSData *data = [NSJSONSerialization dataWithJSONObject:dictionary options:0 error:NULL];
    NSString *encoded = [data base64EncodedStringWithOptions:0];
    encoded = [encoded stringByReplacingOccurrencesOfString:@"+" withString:@"-"];
    encoded = [encoded stringByReplacingOccurrencesOfString:@"/" withString:@"_"];
    return [encoded stringByReplacingOccurrencesOfString:@"=" withString:@""];
}

int main(void)
{
    @autoreleasepool {
        NSBundle *office = [NSBundle bundleWithPath:
            @"/Applications/Microsoft Word 16.113.4.app/Contents/Frameworks/mso30.framework"];
        if (![office load]) return 2;

        // Manufactured parser inputs only: no network request, signature
        // validation bypass, account storage or production credential is used.
        NSString *uid = @"11111111-1111-4111-8111-111111111111";
        NSString *tenant = @"22222222-2222-4222-8222-222222222222";
        NSString *clientInfo = ownedBase64URL(@{@"uid": uid, @"utid": tenant});
        NSDictionary *claims = @{@"aud": @"owned-fixture-client", @"sub": @"owned-subject",
            @"iss": @"https://issuer.owned.invalid/", @"oid": uid, @"tid": tenant,
            @"preferred_username": @"fixture@owned.invalid", @"upn": @"fixture@owned.invalid",
            @"unique_name": @"fixture@owned.invalid", @"ver": @"2.0",
            @"exp": @((long long)[NSDate date].timeIntervalSince1970 + 3600)};
        NSString *jwt = [NSString stringWithFormat:@"%@.%@.owned-signature",
            ownedBase64URL(@{@"alg": @"none", @"typ": @"JWT"}), ownedBase64URL(claims)];
        NSDictionary *input = @{@"access_token": @"owned-access-token",
            @"refresh_token": @"owned-refresh-token", @"token_type": @"Bearer",
            @"scope": @"owned.scope", @"expires_in": @3600,
            @"client_info": clientInfo, @"id_token": jwt};
        BOOL passed = YES;
        for (NSString *name in @[@"MSAIMSIDAADV1TokenResponse", @"MSAIMSIDAADV2TokenResponse"]) {
            Class type = NSClassFromString(name);
            if (!type) return 2;
            NSError *error = nil;
            id response = nil;
            BOOL exception = NO, fields = NO, expiry = NO, roundTrip = NO;
            @try {
                response = [[type alloc] initWithJSONDictionary:input error:&error];
                fields = response && error == nil &&
                    [[response accessToken] isEqualToString:input[@"access_token"]] &&
                    [response idTokenObj] != nil && [[response accountIdentifier]
                        isEqualToString:[NSString stringWithFormat:@"%@.%@", uid, tenant]];
                NSTimeInterval remaining = [[response expiryDate] timeIntervalSinceNow];
                expiry = remaining > 3590 && remaining <= 3600;
                NSDictionary *output = [response jsonDictionary];
                roundTrip = [output[@"access_token"] isEqual:input[@"access_token"]] &&
                    [output[@"id_token"] isEqual:jwt];
            } @catch (NSException *caught) {
                exception = YES;
            }
            printf("OFFICE OWNED TOKEN class=%s fields=%d expiry=%d roundTrip=%d exception=%d errorCode=%ld\n",
                [name UTF8String], fields, expiry, roundTrip, exception, (long)error.code);
            passed &= fields && expiry && roundTrip && !exception;
            [response release];
        }
        return passed ? 0 : 1;
    }
}
