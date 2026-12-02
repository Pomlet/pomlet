#import <Foundation/Foundation.h>
#import <Security/Security.h>
#include <crt_externs.h>
#include <errno.h>
#include <signal.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

#pragma clang diagnostic ignored "-Wdeprecated-declarations"

static BOOL check(OSStatus status, const char *operation)
{
    printf("PRIVATE KEYCHAIN %s status=%d\n", operation, (int)status);
    return status == errSecSuccess;
}

static BOOL transfer(int descriptor, void *buffer, size_t length, BOOL writing)
{
    unsigned char *bytes = buffer;
    while (length != 0) {
        ssize_t count = writing ? write(descriptor, bytes, length) : read(descriptor, bytes, length);
        if (count < 0 && errno == EINTR)
            continue;
        if (count <= 0)
            return NO;
        bytes += count;
        length -= count;
    }
    return YES;
}

static BOOL matchesOwnItem(SecKeychainRef keychain, const unsigned char secret[48])
{
    UInt32 length = 0;
    void *data = NULL;
    OSStatus found = SecKeychainFindGenericPassword(keychain, 18, "pomlet-private-test",
                                                   7, "fixture", &length, &data, NULL);
    BOOL equal = found == errSecSuccess && length == 48 &&
                 data != NULL && memcmp(data, secret, 48) == 0;
    if (data != NULL)
        SecKeychainItemFreeContent(NULL, data);
    return equal;
}

static int reopen(const char *path)
{
    unsigned char password[32], secret[48];
    SecKeychainRef keychain = NULL;
    if (!transfer(STDIN_FILENO, password, sizeof(password), NO) ||
        !transfer(STDIN_FILENO, secret, sizeof(secret), NO) ||
        !check(SecKeychainSetUserInteractionAllowed(false), "child-disable-ui") ||
        !check(SecKeychainOpen(path, &keychain), "child-open"))
        return 1;

    BOOL success = check(SecKeychainUnlock(keychain, sizeof(password), password, true), "child-unlock");
    success &= matchesOwnItem(keychain, secret);
    CFRelease(keychain);
    printf("PRIVATE KEYCHAIN child-round-trip=%d\n", success);
    return success ? 0 : 1;
}

static BOOL verifyReopen(const char *executable, const char *path,
                         unsigned char password[32], unsigned char secret[48])
{
    int descriptors[2];
    if (pipe(descriptors) != 0)
        return NO;

    struct sigaction ignored = {.sa_handler = SIG_IGN}, previous;
    sigemptyset(&ignored.sa_mask);
    if (sigaction(SIGPIPE, &ignored, &previous) != 0) {
        close(descriptors[0]);
        close(descriptors[1]);
        return NO;
    }

    posix_spawn_file_actions_t actions;
    posix_spawn_file_actions_init(&actions);
    posix_spawn_file_actions_adddup2(&actions, descriptors[0], STDIN_FILENO);
    posix_spawn_file_actions_addclose(&actions, descriptors[0]);
    posix_spawn_file_actions_addclose(&actions, descriptors[1]);
    char *arguments[] = {(char *)executable, "--reopen", (char *)path, NULL};
    pid_t child;
    fflush(stdout);
    int spawned = posix_spawn(&child, executable, &actions, NULL, arguments, *_NSGetEnviron());
    posix_spawn_file_actions_destroy(&actions);
    close(descriptors[0]);
    BOOL sent = spawned == 0 &&
                transfer(descriptors[1], password, 32, YES) &&
                transfer(descriptors[1], secret, 48, YES);
    close(descriptors[1]);
    sigaction(SIGPIPE, &previous, NULL);
    if (spawned != 0)
        return NO;

    int status;
    pid_t waited;
    do {
        waited = waitpid(child, &status, 0);
    } while (waited < 0 && errno == EINTR);
    return waited == child && sent &&
           WIFEXITED(status) && WEXITSTATUS(status) == 0;
}

int main(int argc, const char **argv)
{
    @autoreleasepool {
        if (argc == 3 && strcmp(argv[1], "--reopen") == 0)
            return reopen(argv[2]);

        char directory[] = "/private/tmp/pomlet-private-keychain-XXXXXX";
        if (mkdtemp(directory) == NULL)
            return 1;

        NSString *path = [[NSString stringWithUTF8String:directory]
            stringByAppendingPathComponent:@"private.keychain"];
        SecKeychainRef keychain = NULL, previousDefault = NULL, currentDefault = NULL;
        CFArrayRef previousSearch = NULL, currentSearch = NULL;
        SecKeychainItemRef item = NULL;
        OSStatus previousDefaultStatus = SecKeychainCopyDefault(&previousDefault);
        OSStatus previousSearchStatus = SecKeychainCopySearchList(&previousSearch);
        unsigned char password[32], wrongPassword[32], secret[48];
        BOOL success = NO;

        if (!check(SecKeychainSetUserInteractionAllowed(false), "disable-ui") ||
            !check(SecRandomCopyBytes(kSecRandomDefault, sizeof(password), password), "password-random") ||
            !check(SecRandomCopyBytes(kSecRandomDefault, sizeof(secret), secret), "item-random"))
            goto cleanup;

        memcpy(wrongPassword, password, sizeof(password));
        wrongPassword[0] ^= 1;
        if (!check(SecKeychainCreate(path.fileSystemRepresentation, sizeof(password),
                                    password, false, NULL, &keychain), "create"))
            goto cleanup;

        if (!check(SecKeychainAddGenericPassword(keychain, 18, "pomlet-private-test",
                                                7, "fixture", sizeof(secret), secret,
                                                &item), "add-own-item") ||
            !check(SecKeychainLock(keychain), "lock"))
            goto cleanup;

        OSStatus wrong = SecKeychainUnlock(keychain, sizeof(wrongPassword), wrongPassword, true);
        printf("PRIVATE KEYCHAIN wrong-password rejected=%d\n", wrong == errSecAuthFailed);
        if (wrong != errSecAuthFailed ||
            !check(SecKeychainUnlock(keychain, sizeof(password), password, true), "unlock"))
            goto cleanup;

        BOOL equal = matchesOwnItem(keychain, secret);
        printf("PRIVATE KEYCHAIN own-item round-trip=%d\n", equal);
        if (!equal || !check(SecKeychainLock(keychain), "lock-before-child") ||
            !verifyReopen(argv[0], path.fileSystemRepresentation, password, secret) ||
            !check(SecKeychainItemDelete(item), "delete-own-item"))
            goto cleanup;

        success = YES;

cleanup:
        if (item != NULL)
            CFRelease(item);
        if (keychain != NULL) {
            success &= check(SecKeychainDelete(keychain), "delete-own-keychain");
            CFRelease(keychain);
        }

        OSStatus currentDefaultStatus = SecKeychainCopyDefault(&currentDefault);
        OSStatus currentSearchStatus = SecKeychainCopySearchList(&currentSearch);
        BOOL unchangedDefault = previousDefaultStatus == currentDefaultStatus &&
            ((previousDefault == NULL && currentDefault == NULL) ||
             (previousDefault != NULL && currentDefault != NULL && CFEqual(previousDefault, currentDefault)));
        BOOL unchangedSearch = previousSearchStatus == currentSearchStatus &&
            ((previousSearch == NULL && currentSearch == NULL) ||
             (previousSearch != NULL && currentSearch != NULL && CFEqual(previousSearch, currentSearch)));
        printf("PRIVATE KEYCHAIN preferences unchanged=%d\n", unchangedDefault && unchangedSearch);
        success &= unchangedDefault && unchangedSearch;
        if (previousDefault != NULL) CFRelease(previousDefault);
        if (currentDefault != NULL) CFRelease(currentDefault);
        if (previousSearch != NULL) CFRelease(previousSearch);
        if (currentSearch != NULL) CFRelease(currentSearch);
        BOOL removed = [[NSFileManager defaultManager]
            removeItemAtPath:[NSString stringWithUTF8String:directory] error:NULL];
        printf("PRIVATE KEYCHAIN private-directory removed=%d\n", removed);
        success &= removed;
        return success ? 0 : 1;
    }
}
