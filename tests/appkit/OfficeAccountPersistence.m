#define __STDC_WANT_LIB_EXT1__ 1
#import <Foundation/Foundation.h>
#import <Security/Security.h>
#include <crt_externs.h>
#include <errno.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/resource.h>
#include <sys/wait.h>
#include <unistd.h>

#pragma clang diagnostic ignored "-Wdeprecated-declarations"

@interface NSObject (OwnedAccountPersistence)
- (id)initWithAccessGroup:(NSString *)group andService:(NSString *)service;
- (BOOL)write:(NSString *)key accountTitle:(NSString *)title value:(NSString *)value;
- (NSString *)read:(NSString *)key;
@end

static NSString *const recordKey = @"pomlet-owned-account-record";
static NSString *const recordValue = @"{\"fixture\":\"owned-persistence-only\"}";

static BOOL roundTrip(BOOL save) {
    id store = [[NSClassFromString(@"MOAAccountStore") alloc]
        initWithAccessGroup:@"pomlet.owned.account.persistence" andService:@"pomlet-owned-account-store"];
    if (!store) return NO;
    BOOL written = !save || [store write:recordKey accountTitle:@"Owned fixture" value:recordValue];
    // Only this fixture's known record is read and compared inside the process.
    // Never run against Word's real account store or log the returned object.
    BOOL matched = written && [[store read:recordKey] isEqualToString:recordValue];
    printf("OFFICE ACCOUNT save=%d written=%d matched=%d\n", save, written, matched);
    [store release];
    return matched;
}

int main(int argc, char **argv) {
    struct rlimit noCore = {0, 0};
    setrlimit(RLIMIT_CORE, &noCore);
    setvbuf(stdout, NULL, _IOLBF, 0);
    alarm(45);

    @autoreleasepool {
        if (!getenv("POMLET_OWNED_CACHE_PREFIX") ||
            ![[NSFileManager defaultManager] fileExistsAtPath:@"/private/var/db/pomlet-owned-cache-marker"])
            return 2;
        BOOL reopen = argc == 2 && !strcmp(argv[1], "--read");
        if (argc != 1 && !reopen) return 2;
        if (![[NSBundle bundleWithPath:@"/Applications/Microsoft Word 16.113.4.app/Contents/Frameworks/mso30.framework"] load])
            return 2;
        SecKeychainSetUserInteractionAllowed(false);
        if (reopen) return roundTrip(NO) ? 0 : 1;

        SecKeychainRef previous = NULL;
        OSStatus existing = SecKeychainCopyDefault(&previous);
        if (previous) CFRelease(previous);
        if (existing != errSecNoDefaultKeychain) return 2;

        char directory[] = "/private/tmp/pomlet-office-account-XXXXXX";
        if (!mkdtemp(directory)) return 2;
        NSString *path = [[NSString stringWithUTF8String:directory] stringByAppendingPathComponent:@"owned.keychain"];
        unsigned char password[32] = {0};
        SecKeychainRef keychain = NULL;
        OSStatus status = SecRandomCopyBytes(kSecRandomDefault, sizeof(password), password);
        if (!status)
            status = SecKeychainCreate(path.fileSystemRepresentation, sizeof(password), password, false, NULL, &keychain);
        memset_s(password, sizeof(password), 0, sizeof(password));
        if (!status) status = SecKeychainSetSearchList((CFArrayRef)@[(id)keychain]);
        if (!status) status = SecKeychainSetDefault(keychain);
        printf("OFFICE ACCOUNT defaultCreated=%d status=%d\n", keychain != NULL, (int)status);

        BOOL passed = !status && roundTrip(YES);
        if (passed) {
            // Fresh executable, sharing only the disposable prefix's real
            // unlocked securityd service, as normal separate clients do.
            pid_t child;
            char *arguments[] = {argv[0], "--read", NULL};
            int spawned = posix_spawn(&child, argv[0], NULL, NULL, arguments, *_NSGetEnviron());
            int childStatus = 0;
            pid_t waited = -1;
            if (!spawned) {
                do { waited = waitpid(child, &childStatus, 0); } while (waited < 0 && errno == EINTR);
            }
            passed = !spawned && waited == child && WIFEXITED(childStatus) && WEXITSTATUS(childStatus) == 0;
            printf("OFFICE ACCOUNT freshProcess=%d\n", passed);
        }

        if (keychain) {
            OSStatus deleted = SecKeychainDelete(keychain);
            CFRelease(keychain);
            passed = deleted == errSecSuccess && passed;
        }
        passed = rmdir(directory) == 0 && passed;
        return passed ? 0 : 1;
    }
}
