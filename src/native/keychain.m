#define __STDC_WANT_LIB_EXT1__ 1
#import <Foundation/Foundation.h>
#import <Security/Security.h>
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/resource.h>
#include <sys/stat.h>
#include <unistd.h>

#pragma clang diagnostic ignored "-Wdeprecated-declarations"

// The name dates from when Pomlet, then named Oriel, ran Word only; prefixes list this file as
// their default keychain, so it stays.
static NSString *managedPath(void) {
    return [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Keychains/oriel-word.keychain"];
}

static BOOL exists(NSString *path) {
    struct stat metadata;
    return lstat(path.fileSystemRepresentation, &metadata) == 0;
}

static OSStatus defaultMetadata(BOOL *available, BOOL *managed) {
    SecKeychainRef current = NULL;
    OSStatus status = SecKeychainCopyDefault(&current);
    *available = status == errSecSuccess && current != NULL;
    *managed = NO;
    if (current) {
        char path[4096] = {0};
        UInt32 length = sizeof(path);
        OSStatus pathStatus = SecKeychainGetPath(current, &length, path);
        if (pathStatus == errSecSuccess) {
            NSString *name = [NSString stringWithUTF8String:path];
            *managed = [name isEqual:managedPath()] || [name isEqual:[managedPath() stringByAppendingString:@"-db"]];
        } else if (status == errSecSuccess) {
            status = pathStatus;
        }
        CFRelease(current);
    }
    return status;
}

static BOOL readPassword(unsigned char password[64]) {
    size_t used = 0;
    while (used < 64) {
        ssize_t count = read(STDIN_FILENO, password + used, 64 - used);
        if (count < 0 && errno == EINTR) continue;
        if (count <= 0) return NO;
        used += count;
    }
    return YES;
}

int main(int argc, const char **argv) {
    struct rlimit noCore = {0, 0};
    if (setrlimit(RLIMIT_CORE, &noCore)) return 3;
    alarm(15);
    @autoreleasepool {
        if (argc != 2 || (strcmp(argv[1], "status") && strcmp(argv[1], "create") && strcmp(argv[1], "unlock"))) return 2;
        SecKeychainSetUserInteractionAllowed(false);
        BOOL available = NO, managed = NO, created = NO;
        OSStatus status = defaultMetadata(&available, &managed);
        BOOL occupied = exists(managedPath()) || exists([managedPath() stringByAppendingString:@"-db"]);
        unsigned char password[64] = {0};
        SecKeychainRef keychain = NULL;

        if (!strcmp(argv[1], "create")) {
            if (status != errSecNoDefaultKeychain || occupied) {
                status = errSecDuplicateItem;
            } else if (!readPassword(password)) {
                status = errSecParam;
            } else {
                NSString *directory = [managedPath() stringByDeletingLastPathComponent];
                NSError *error = nil;
                if (![[NSFileManager defaultManager] createDirectoryAtPath:directory withIntermediateDirectories:YES
                    attributes:@{NSFilePosixPermissions: @0700} error:&error]) {
                    status = errSecIO;
                } else {
                    status = SecKeychainCreate(managedPath().fileSystemRepresentation, sizeof(password), password, false, NULL, &keychain);
                    created = status == errSecSuccess;
                    if (created) {
                        CFArrayRef previous = NULL;
                        status = SecKeychainCopySearchList(&previous);
                        if (status == errSecSuccess) {
                            NSMutableArray *search = previous ? [NSMutableArray arrayWithArray:(NSArray *)previous] : [NSMutableArray array];
                            if (![search containsObject:(id)keychain]) [search addObject:(id)keychain];
                            status = SecKeychainSetSearchList((CFArrayRef)search);
                        }
                        if (previous) CFRelease(previous);
                        if (status == errSecSuccess) {
                            BOOL found = NO, own = NO;
                            OSStatus beforeDefault = defaultMetadata(&found, &own);
                            if (beforeDefault == errSecNoDefaultKeychain) status = SecKeychainSetDefault(keychain);
                            else status = beforeDefault == errSecSuccess && own ? errSecSuccess : errSecDuplicateItem;
                        }
                        if (status != errSecSuccess) {
                            // Delete only this newly created empty keychain. Its
                            // removal preserves independently selected defaults.
                            SecKeychainDelete(keychain);
                        }
                    }
                }
            }
        } else if (!strcmp(argv[1], "unlock")) {
            // A prefix that lost its default keychain setting (a new prefix given the managed keychain back)
            // adopts the managed keychain again, but only once its secret has unlocked it.
            BOOL adopt = status == errSecNoDefaultKeychain && occupied;
            if ((status != errSecSuccess || !managed) && !adopt) {
                status = errSecNoDefaultKeychain;
            } else if (!readPassword(password)) {
                status = errSecParam;
            } else {
                status = SecKeychainOpen(managedPath().fileSystemRepresentation, &keychain);
                if (status == errSecSuccess)
                    status = SecKeychainUnlock(keychain, sizeof(password), password, true);
                if (status == errSecSuccess && adopt)
                    status = SecKeychainSetDefault(keychain);
            }
        }
        memset_s(password, sizeof(password), 0, sizeof(password));
        if (keychain) CFRelease(keychain);
        OSStatus defaultStatus = defaultMetadata(&available, &managed);
        occupied = exists(managedPath()) || exists([managedPath() stringByAppendingString:@"-db"]);
        if (created && (defaultStatus != errSecSuccess || !managed)) status = errSecNoDefaultKeychain;
        NSDictionary *metadata = @{@"status": @(status), @"default_status": @(defaultStatus),
            @"default_available": @(available), @"managed": @(managed),
            @"managed_exists": @(occupied), @"created": @(created)};
        NSData *json = [NSJSONSerialization dataWithJSONObject:metadata options:0 error:NULL];
        if (!json) return 1;
        fwrite(json.bytes, 1, json.length, stdout);
        putchar('\n');
        return status == errSecSuccess || (!strcmp(argv[1], "status") && status == errSecNoDefaultKeychain) ? 0 : 1;
    }
}
