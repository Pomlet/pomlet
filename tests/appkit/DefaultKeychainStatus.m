#import <Foundation/Foundation.h>
#import <Security/Security.h>
#include <stdio.h>

#pragma clang diagnostic ignored "-Wdeprecated-declarations"

// Metadata only: never enumerate keychains or retrieve any stored item.
int main(void) {
    @autoreleasepool {
        SecKeychainRef keychain = NULL;
        OSStatus status = SecKeychainCopyDefault(&keychain);
        printf("DEFAULT KEYCHAIN status=%d available=%d\n", (int)status, keychain != NULL);
        if (keychain) CFRelease(keychain);
        return status == errSecSuccess || status == errSecNoDefaultKeychain ? 0 : 1;
    }
}
