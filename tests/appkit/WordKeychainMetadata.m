#define __STDC_WANT_LIB_EXT1__ 1
#import <Foundation/Foundation.h>
#import <Security/Security.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/resource.h>
#include <unistd.h>

#pragma clang diagnostic ignored "-Wdeprecated-declarations"

static BOOL countReferences(SecKeychainRef keychain, NSString *label, const char *name, CFIndex *count) {
    NSMutableDictionary *query = [NSMutableDictionary dictionaryWithDictionary:@{
        (id)kSecClass: (id)kSecClassGenericPassword,
        (id)kSecMatchSearchList: @[(id)keychain],
        (id)kSecMatchLimit: (id)kSecMatchLimitAll,
        (id)kSecReturnRef: @YES,
        (id)kSecReturnData: @NO,
        (id)kSecReturnAttributes: @NO,
    }];
    if (label) query[(id)kSecAttrLabel] = label;
    CFTypeRef result = NULL;
    OSStatus status = SecItemCopyMatching((CFDictionaryRef)query, &result);
    BOOL opaque = YES;
    *count = 0;
    if (status == errSecSuccess) {
        opaque = result && CFGetTypeID(result) == CFArrayGetTypeID();
        if (opaque) {
            CFArrayRef items = (CFArrayRef)result;
            *count = CFArrayGetCount(items);
            for (CFIndex i = 0; i < *count; i++)
                opaque &= CFGetTypeID(CFArrayGetValueAtIndex(items, i)) == SecKeychainItemGetTypeID();
        }
    }
    BOOL available = opaque && (status == errSecSuccess || status == errSecItemNotFound);
    printf("WORD KEYCHAIN metadata=%s status=%d available=%d opaqueReferences=%d count=%ld\n",
        name, (int)status, available, opaque, (long)(available ? *count : 0));
    if (result) CFRelease(result);
    return available;
}

static BOOL isWordPrivateDefault(SecKeychainRef keychain) {
    char path[4096] = {0};
    UInt32 length = sizeof(path);
    if (SecKeychainGetPath(keychain, &length, path) != errSecSuccess) return NO;
    NSString *expected = [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Keychains/pomlet-word.keychain"];
    NSString *actual = [NSString stringWithUTF8String:path];
    return [actual isEqual:expected] || [actual isEqual:[expected stringByAppendingString:@"-db"]];
}

int main(int argc, const char **argv) {
    BOOL owned = argc == 2 && !strcmp(argv[1], "--owned");
    BOOL word = argc == 2 && !strcmp(argv[1], "--word-private");
    if (!owned && !word) return 2;
    struct rlimit noCore = {0, 0};
    if (setrlimit(RLIMIT_CORE, &noCore)) return 2;
    alarm(20);
    setvbuf(stdout, NULL, _IOLBF, 0);
    @autoreleasepool {
        SecKeychainSetUserInteractionAllowed(false);
        SecKeychainRef keychain = NULL;
        if (word) {
            OSStatus status = SecKeychainCopyDefault(&keychain);
            if (status != errSecSuccess || !keychain || !isWordPrivateDefault(keychain)) {
                printf("WORD KEYCHAIN managedDefault=0 status=%d\n", (int)status);
                if (keychain) CFRelease(keychain);
                return 2;
            }
            // Read-only, explicitly scoped to Pomlet's Word keychain. Never ask
            // for attributes or secret data, or enumerate another keychain.
            CFIndex count;
            BOOL passed = countReferences(keychain, nil, "all", &count);
            passed &= countReferences(keychain, @"Microsoft Credentials", "oneauth", &count);
            passed &= countReferences(keychain, @"Microsoft Office Identities Cache2", "office-cache", &count);
            passed &= countReferences(keychain, @"Microsoft Office Identities Settings2", "office-settings", &count);
            CFRelease(keychain);
            return passed ? 0 : 1;
        }

        if (!getenv("POMLET_OWNED_CACHE_PREFIX") ||
            ![[NSFileManager defaultManager] fileExistsAtPath:@"/private/var/db/pomlet-owned-cache-marker"]) return 2;
        char directory[] = "/private/tmp/pomlet-owned-metadata-XXXXXX";
        if (!mkdtemp(directory)) return 2;
        NSString *path = [[NSString stringWithUTF8String:directory] stringByAppendingPathComponent:@"owned.keychain"];
        unsigned char password[32] = {0}, secret[32] = {0};
        BOOL random = SecRandomCopyBytes(kSecRandomDefault, sizeof(password), password) == errSecSuccess &&
            SecRandomCopyBytes(kSecRandomDefault, sizeof(secret), secret) == errSecSuccess;
        OSStatus created = random ? SecKeychainCreate(path.fileSystemRepresentation,
            sizeof(password), password, false, NULL, &keychain) : errSecParam;
        memset_s(password, sizeof(password), 0, sizeof(password));
        BOOL passed = NO;
        if (created == errSecSuccess) {
            NSDictionary *item = @{
                (id)kSecClass: (id)kSecClassGenericPassword,
                (id)kSecUseKeychain: (id)keychain,
                (id)kSecAttrService: @"pomlet.owned.metadata",
                (id)kSecAttrAccount: @"owned-not-an-account",
                (id)kSecAttrLabel: @"pomlet.owned.metadata",
                (id)kSecValueData: [NSData dataWithBytes:secret length:sizeof(secret)],
            };
            OSStatus added = SecItemAdd((CFDictionaryRef)item, NULL);
            CFIndex count;
            passed = added == errSecSuccess && countReferences(keychain, nil, "owned", &count) && count == 1;
            SecKeychainDelete(keychain);
        }
        memset_s(secret, sizeof(secret), 0, sizeof(secret));
        if (keychain) CFRelease(keychain);
        rmdir(directory);
        printf("WORD KEYCHAIN ownedReferenceOnly=%d createdStatus=%d\n", passed, (int)created);
        return passed ? 0 : 1;
    }
}
