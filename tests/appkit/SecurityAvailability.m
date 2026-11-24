#import <Foundation/Foundation.h>
#import <Security/Security.h>
#include <stdio.h>

#pragma clang diagnostic ignored "-Wdeprecated-declarations"

// Read platform readiness only; never fetch keychain items or credentials.
int main(void) {
    @autoreleasepool {
        SecKeychainRef keychain = NULL;
        OSStatus status = SecKeychainCopyDefault(&keychain);
        printf("Default keychain status=%d available=%d\n", (int)status, keychain != NULL);
        if (keychain) {
            SecKeychainStatus flags = 0;
            status = SecKeychainGetStatus(keychain, &flags);
            printf("Keychain readiness status=%d flags=%u\n", (int)status, (unsigned)flags);
            CFRelease(keychain);
        }

        AuthorizationRef authorization = NULL;
        status = AuthorizationCreate(NULL, NULL, kAuthorizationFlagDefaults, &authorization);
        printf("Authorization service status=%d available=%d\n", (int)status, authorization != NULL);
        if (authorization) AuthorizationFree(authorization, kAuthorizationFlagDefaults);
        return 0;
    }
}
