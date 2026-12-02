#include <Security/Security.h>
#include <CoreFoundation/CoreFoundation.h>
#include <stdio.h>
#include <signal.h>
#include <stdlib.h>
#include <string.h>
#include <sys/resource.h>
#include <unistd.h>

static CFIndex arrayCount(CFDictionaryRef dictionary, CFStringRef key) {
    CFTypeRef value = dictionary ? CFDictionaryGetValue(dictionary, key) : NULL;
    return value && CFGetTypeID(value) == CFArrayGetTypeID() ? CFArrayGetCount(value) : 0;
}

static void deadline(int unused) {
    const char message[] = "WORD SIGNATURE deadline=1\n";
    write(STDOUT_FILENO, message, sizeof(message) - 1);
    _exit(124);
}

int main(int argc, char **argv) {
    struct rlimit noCore = {0, 0};
    setrlimit(RLIMIT_CORE, &noCore);
    setvbuf(stdout, NULL, _IOLBF, 0);
    signal(SIGALRM, deadline);
    alarm(90);
    if (!getenv("POMLET_OWNED_CACHE_PREFIX") || access("/private/var/db/pomlet-owned-cache-marker", F_OK)) return 2;
    Boolean codeOnly = argc == 2 && !strcmp(argv[1], "--code-only");
    Boolean unsignedControl = argc == 2 && !strcmp(argv[1], "--unsigned");
    Boolean tamperedControl = argc == 2 && !strcmp(argv[1], "--tampered");
    Boolean copyControl = argc == 2 && !strcmp(argv[1], "--owned-copy");
    if (argc != 1 && !(codeOnly || unsignedControl || tamperedControl || copyControl)) return 2;

    // Read only the installed application's public code signature, never its
    // account storage or a running process's authentication data.
    CFStringRef ownPath = unsignedControl ? CFStringCreateWithCString(NULL, argv[0], kCFStringEncodingUTF8) : NULL;
    CFStringRef selected = unsignedControl ? ownPath : tamperedControl || copyControl ?
        CFSTR("/private/var/db/pomlet-owned-word.app") : CFSTR("/Applications/Microsoft Word 16.113.4.app");
    CFURLRef path = CFURLCreateWithFileSystemPath(NULL, selected, kCFURLPOSIXPathStyle, !unsignedControl);
    SecStaticCodeRef code = NULL;
    OSStatus created = SecStaticCodeCreateWithPath(path, kSecCSDefaultFlags, &code);
    CFDictionaryRef info = NULL;
    OSStatus metadata = !created ? SecCodeCopySigningInformation(code, kSecCSSigningInformation, &info) : created;
    CFTypeRef team = info ? CFDictionaryGetValue(info, kSecCodeInfoTeamIdentifier) : NULL;
    CFTypeRef entitlements = info ? CFDictionaryGetValue(info, kSecCodeInfoEntitlementsDict) : NULL;
    BOOL dictionary = entitlements && CFGetTypeID(entitlements) == CFDictionaryGetTypeID();
    printf("WORD SIGNATURE created=%d metadata=%d teamPresent=%d entitlementDictionary=%d keychainGroups=%ld appGroups=%ld\n",
        (int)created, (int)metadata, team != NULL, dictionary,
        (long)(dictionary ? arrayCount(entitlements, CFSTR("keychain-access-groups")) : 0),
        (long)(dictionary ? arrayCount(entitlements, CFSTR("com.apple.security.application-groups")) : 0));

    SecRequirementRef requirement = NULL;
    OSStatus parsed = SecRequirementCreateWithString(CFSTR("anchor apple generic"), 0, &requirement);
    const char *gate = getenv("POMLET_OWNED_SIGNING_TRACE_GATE");
    if (gate && strcmp(gate, "/private/var/db/pomlet-owned-signing-trace-go")) return 2;
    if (gate) {
        puts("WORD SIGNATURE traceReady=1");
        unsigned ticks = 0;
        while (access(gate, F_OK)) {
            if (++ticks > 400) return 2;
            usleep(50000);
        }
    }
    // Pinned Security CSCommon.h: disable all network access during validation.
    const SecCSFlags noNetwork = 1u << 29;
    // Process-signature proof checks executable pages and the signed entitlement
    // slot. Full bundle-resource sealing is a separate, substantially larger check.
    SecCSFlags flags = noNetwork | kSecCSSingleThreaded | kSecCSStrictValidate;
    if (codeOnly || unsignedControl || tamperedControl || copyControl) flags |= kSecCSDoNotValidateResources;
    OSStatus validated = !created && !parsed ? SecStaticCodeCheckValidity(code,
        flags, requirement) :
        created ? created : parsed;
    printf("WORD SIGNATURE requirement=%d appleAnchorValidation=%d\n", (int)parsed, (int)validated);
    if (gate) {
        unsigned ticks = 0;
        while (!access(gate, F_OK)) {
            if (++ticks > 400) return 2;
            usleep(50000);
        }
    }

    if (requirement) CFRelease(requirement);
    if (info) CFRelease(info);
    if (code) CFRelease(code);
    if (path) CFRelease(path);
    if (ownPath) CFRelease(ownPath);
    if (unsignedControl || tamperedControl) {
        OSStatus expected = unsignedControl ? errSecCSUnsigned : errSecCSSignatureFailed;
        return !created && !parsed && validated == expected ? 0 : 1;
    }
    return !metadata && !parsed && !validated ? 0 : 1;
}
