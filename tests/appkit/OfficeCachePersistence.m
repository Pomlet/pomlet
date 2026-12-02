#define __STDC_WANT_LIB_EXT1__ 1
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

@interface NSObject (OwnedOfficePersistence)
- (id)initWithGroup:(NSString *)group trustedApplications:(NSArray *)applications error:(NSError **)error;
- (NSDictionary *)defaultCacheQuery;
- (void)setDefaultCacheQuery:(NSDictionary *)query;
- (id)initWithJSONDictionary:(NSDictionary *)dictionary error:(NSError **)error;
- (id)generateCacheKey;
- (BOOL)saveToken:(id)item key:(id)key serializer:(id)serializer context:(id)context error:(NSError **)error;
- (id)tokenWithKey:(id)key serializer:(id)serializer context:(id)context error:(NSError **)error;
- (NSString *)secret;
- (NSString *)environment;
- (NSString *)clientId;
@end

static BOOL transfer(int descriptor, void *buffer, size_t length, BOOL writing) {
    unsigned char *bytes = buffer;
    while (length) {
        ssize_t count = writing ? write(descriptor, bytes, length) : read(descriptor, bytes, length);
        if (count < 0 && errno == EINTR) continue;
        if (count <= 0) return NO;
        bytes += count;
        length -= count;
    }
    return YES;
}

static BOOL cacheRoundTrip(SecKeychainRef keychain, const unsigned char bytes[32], BOOL save, BOOL scoped) {
    NSError *error = nil;
    id cache = [[[NSClassFromString(@"MSAIMSIDMacKeychainTokenCache") alloc]
        initWithGroup:@"pomlet.owned.persistence" trustedApplications:nil error:&error] autorelease];
    printf("OFFICE PERSISTENCE cacheCreated=%d errorCode=%ld\n", cache != nil, (long)error.code);
    if (!cache || error) return NO;

    if (scoped) {
        NSMutableDictionary *query = [[cache defaultCacheQuery] mutableCopy];
        if (!query) return NO;
        [query setObject:(id)keychain forKey:(id)kSecUseKeychain];
        [query setObject:@[(id)keychain] forKey:(id)kSecMatchSearchList];
        [cache setDefaultCacheQuery:query];
        [query release];
    }

    NSString *secret = [[NSData dataWithBytes:bytes length:32] base64EncodedStringWithOptions:0];
    id item = [[[NSClassFromString(@"MSAIMSIDCredentialCacheItem") alloc] initWithJSONDictionary:@{
        @"credential_type": @"RefreshToken",
        @"client_id": @"11111111-1111-4111-8111-111111111111",
        @"home_account_id": @"owned-user.owned-tenant",
        @"environment": @"login.microsoftonline.com", @"realm": @"owned-tenant", @"secret": secret
    } error:&error] autorelease];
    id key = [item generateCacheKey];
    id serializer = [[[NSClassFromString(@"MSAIMSIDCacheItemJsonSerializer") alloc] init] autorelease];
    if (!item || !key || !serializer || error) {
        printf("OFFICE PERSISTENCE fixtureCreated=0 errorCode=%ld\n", (long)error.code);
        return NO;
    }

    if (save) {
        BOOL saved = [cache saveToken:item key:key serializer:serializer context:nil error:&error];
        printf("OFFICE PERSISTENCE saved=%d errorCode=%ld\n", saved, (long)error.code);
        if (!saved || error) return NO;
    }
    id loaded = [cache tokenWithKey:key serializer:serializer context:nil error:&error];
    BOOL matched = loaded && !error && [[loaded secret] isEqual:secret] &&
        [[loaded environment] isEqual:[item environment]] && [[loaded clientId] isEqual:[item clientId]];
    printf("OFFICE PERSISTENCE loaded=%d matched=%d errorCode=%ld\n", loaded != nil, matched, (long)error.code);
    return matched;
}

static BOOL verifyChild(const char *executable, const char *path, unsigned char password[32], unsigned char secret[32], BOOL scoped, BOOL ambient) {
    int descriptors[2];
    if (pipe(descriptors)) return NO;
    struct sigaction ignored = {.sa_handler = SIG_IGN}, previous;
    sigemptyset(&ignored.sa_mask);
    if (sigaction(SIGPIPE, &ignored, &previous)) return NO;
    posix_spawn_file_actions_t actions;
    posix_spawn_file_actions_init(&actions);
    posix_spawn_file_actions_adddup2(&actions, descriptors[0], STDIN_FILENO);
    posix_spawn_file_actions_addclose(&actions, descriptors[0]);
    posix_spawn_file_actions_addclose(&actions, descriptors[1]);
    char *arguments[] = {(char *)executable, scoped ? "--reopen" : ambient ? "--reopen-default-ambient" : "--reopen-default", (char *)path, NULL};
    pid_t child;
    fflush(stdout);
    int spawned = posix_spawn(&child, executable, &actions, NULL, arguments, *_NSGetEnviron());
    posix_spawn_file_actions_destroy(&actions);
    close(descriptors[0]);
    BOOL sent = spawned == 0 && transfer(descriptors[1], password, 32, YES) && transfer(descriptors[1], secret, 32, YES);
    close(descriptors[1]);
    sigaction(SIGPIPE, &previous, NULL);
    if (spawned) return NO;
    int status;
    pid_t waited;
    do { waited = waitpid(child, &status, 0); } while (waited < 0 && errno == EINTR);
    return sent && waited == child && WIFEXITED(status) && WEXITSTATUS(status) == 0;
}

// Run ONLY in the disposable prefix whose marker is created by the owned test
// runner. Cache APIs synchronize whole buckets, so synthetic IDs alone are not
// isolation. The default-cache modes must never run in the real Word prefix.
int main(int argc, const char **argv) {
    alarm(30);
    setvbuf(stdout, NULL, _IOLBF, 0);
    @autoreleasepool {
        if (!getenv("POMLET_OWNED_CACHE_PREFIX") ||
            ![[NSFileManager defaultManager] fileExistsAtPath:@"/private/var/db/pomlet-owned-cache-marker"]) return 2;
        if (![[NSBundle bundleWithPath:@"/Applications/Microsoft Word 16.113.4.app/Contents/Frameworks/mso30.framework"] load]) return 2;
        SecKeychainSetUserInteractionAllowed(false);
        unsigned char password[32], secret[32];
        SecKeychainRef keychain = NULL;
        if (argc == 3 && (!strcmp(argv[1], "--reopen") || !strcmp(argv[1], "--reopen-default") || !strcmp(argv[1], "--reopen-default-ambient"))) {
            BOOL ok = transfer(STDIN_FILENO, password, 32, NO) && transfer(STDIN_FILENO, secret, 32, NO) &&
                SecKeychainOpen(argv[2], &keychain) == errSecSuccess &&
                (!strcmp(argv[1], "--reopen-default-ambient") || SecKeychainUnlock(keychain, 32, password, true) == errSecSuccess) && cacheRoundTrip(keychain, secret, NO, !strcmp(argv[1], "--reopen"));
            if (keychain) CFRelease(keychain);
            memset_s(password, sizeof(password), 0, sizeof(password));
            memset_s(secret, sizeof(secret), 0, sizeof(secret));
            printf("OFFICE PERSISTENCE freshProcess=%d\n", ok);
            return ok ? 0 : 1;
        }
        BOOL withoutDefault = argc == 2 && !strcmp(argv[1], "--without-default");
        BOOL ambient = argc == 2 && !strcmp(argv[1], "--ambient-owned-default");
        BOOL createDefault = argc == 2 && (!strcmp(argv[1], "--create-owned-default") || ambient);
        BOOL scoped = !withoutDefault && !createDefault;
        BOOL saveManaged = argc == 2 && !strcmp(argv[1], "--save-managed-default");
        BOOL readManaged = argc == 2 && !strcmp(argv[1], "--read-managed-default");
        if (saveManaged || readManaged) {
            // Fixed, exclusively local fixture material; never a provider token.
            unsigned char fixture[32] = "owned-cache-fixture-not-a-token";
            BOOL ok = cacheRoundTrip(NULL, fixture, saveManaged, NO);
            memset_s(fixture, sizeof(fixture), 0, sizeof(fixture));
            return ok ? 0 : 1;
        }
        if (argc != 1 && !withoutDefault && !createDefault) return 2;
        char directory[] = "/private/tmp/pomlet-office-cache-XXXXXX";
        if (!mkdtemp(directory)) return 1;
        NSString *path = [[NSString stringWithUTF8String:directory] stringByAppendingPathComponent:@"owned.keychain"];
        BOOL random = SecRandomCopyBytes(kSecRandomDefault, 32, password) == errSecSuccess &&
            SecRandomCopyBytes(kSecRandomDefault, 32, secret) == errSecSuccess;
        OSStatus created = random ? SecKeychainCreate(path.fileSystemRepresentation, 32, password, false, NULL, &keychain) : errSecParam;
        printf("OFFICE PERSISTENCE keychainCreated=%d status=%d\n", keychain != NULL, (int)created);
        if (created == errSecSuccess && createDefault) {
            OSStatus list = SecKeychainSetSearchList((CFArrayRef)@[(id)keychain]);
            OSStatus set = SecKeychainSetDefault(keychain);
            printf("OFFICE PERSISTENCE ownedDefault status=%d searchListStatus=%d\n", (int)set, (int)list);
            if (set != errSecSuccess || list != errSecSuccess) created = errSecParam;
        }
        BOOL unlocked = YES;
        if (ambient) {
            unlocked = SecKeychainLock(keychain) == errSecSuccess && SecKeychainUnlock(keychain, 32, password, true) == errSecSuccess;
        }
        BOOL ok = unlocked && created == errSecSuccess && cacheRoundTrip(keychain, secret, YES, scoped) &&
            (ambient || SecKeychainLock(keychain) == errSecSuccess) && verifyChild(argv[0], path.fileSystemRepresentation, password, secret, scoped, ambient);
        if (keychain) { SecKeychainDelete(keychain); CFRelease(keychain); }
        memset_s(password, sizeof(password), 0, sizeof(password));
        memset_s(secret, sizeof(secret), 0, sizeof(secret));
        rmdir(directory);
        return ok ? 0 : 1;
    }
}
