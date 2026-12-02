#include <Security/Security.h>
#include <dlfcn.h>
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/resource.h>
#include <unistd.h>

static void deadline(int unused) {
    const char message[] = "PINNED SIGNATURE deadline=1\n";
    write(STDOUT_FILENO, message, sizeof(message) - 1);
    _exit(124);
}

int main(int argc, char **argv) {
    struct rlimit core = {0, 0};
    if (setrlimit(RLIMIT_CORE, &core) || !getenv("POMLET_OWNED_CACHE_PREFIX")
        || access("/private/var/db/pomlet-owned-cache-marker", F_OK)) return 2;
    setvbuf(stdout, NULL, _IOLBF, 0);
    signal(SIGALRM, deadline);
    alarm(90);

    OSStatus (*create)(int, SecStaticCodeRef *) = dlsym(RTLD_DEFAULT, "pomletCreatePinnedSigningCode");
    int (*preserved)(SecStaticCodeRef) = dlsym(RTLD_DEFAULT, "pomletPinnedSigningOffsetPreserved");
    OSStatus (*reset)(SecStaticCodeRef) = dlsym(RTLD_DEFAULT, "pomletResetPinnedSigningCode");
    if (!create || !preserved || !reset || argc != 1) return 2;
    int wrong = open(argv[0], O_RDONLY);
    SecStaticCodeRef mismatch = NULL;
    OSStatus bound = wrong < 0 ? errSecParam : create(wrong, &mismatch);
    if (wrong >= 0) close(wrong);
    if (bound != errSecCSStaticCodeChanged || mismatch) return 2;
    const char *executable = "/private/var/db/pomlet-owned-word.app/Contents/MacOS/Microsoft Word";
    int descriptor = open(executable, O_RDONLY);
    if (descriptor < 0 || lseek(descriptor, 17, SEEK_SET) != 17) return 2;
    SecStaticCodeRef pinned = NULL;
    OSStatus created = create(descriptor, &pinned);
    if (created || !pinned) return 2;
    CFDictionaryRef information = NULL;
    if (SecCodeCopySigningInformation(pinned, kSecCSSigningInformation, &information)) return 2;
    CFRelease(information);
    int callerPosition = lseek(descriptor, 0, SEEK_CUR) == 17;
    if (!preserved(pinned) || close(descriptor)) return 2;

    int ready = open("/private/var/db/pomlet-pinned-signing-ready", O_CREAT | O_EXCL | O_WRONLY, 0600);
    if (ready < 0 || close(ready)) return 2;
    puts("PINNED SIGNATURE ready=1");
    while (access("/private/var/db/pomlet-pinned-signing-go", F_OK)) usleep(20000);

    SecRequirementRef requirement = NULL;
    OSStatus parsed = SecRequirementCreateWithString(CFSTR("anchor apple generic"), 0, &requirement);
    printf("PINNED SIGNATURE requirement=%d\n", (int)parsed);
    if (parsed) return 2;
    const SecCSFlags flags = (1u << 29) | kSecCSSingleThreaded | kSecCSStrictValidate | kSecCSDoNotValidateResources;
    if (reset(pinned)) return 2;
    OSStatus validated = SecStaticCodeCheckValidity(pinned, flags, requirement);
    printf("PINNED SIGNATURE pinnedStatus=%d\n", (int)validated);
    int position = callerPosition && preserved(pinned);

    CFURLRef path = CFURLCreateWithFileSystemPath(NULL, CFSTR("/private/var/db/pomlet-owned-word.app"), kCFURLPOSIXPathStyle, true);
    SecStaticCodeRef replacement = NULL;
    OSStatus replaced = SecStaticCodeCreateWithPath(path, 0, &replacement);
    if (!replaced) replaced = SecStaticCodeCheckValidity(replacement, flags, requirement);
    int passed = validated == 0 && replaced == errSecCSSignatureFailed && position;
    printf("PINNED SIGNATURE original=%d replacement=%d offsetPreserved=%d passed=%d\n",
        (int)validated, (int)replaced, position, passed);
    if (passed) {
        int done = open("/private/var/db/pomlet-pinned-signing-validated", O_CREAT | O_EXCL | O_WRONLY, 0600);
        if (done < 0 || close(done)) return 2;
        while (access("/private/var/db/pomlet-pinned-signing-tampered", F_OK)) usleep(20000);
        if (reset(pinned)) return 2;
        OSStatus tampered = SecStaticCodeCheckValidity(pinned, flags, requirement);
        passed = tampered == errSecCSSignatureFailed && preserved(pinned);
        printf("PINNED SIGNATURE inPlaceTamper=%d offsetPreserved=%d passed=%d\n",
            (int)tampered, preserved(pinned), passed);
    }
    if (replacement) CFRelease(replacement);
    CFRelease(path);
    CFRelease(requirement);
    CFRelease(pinned);
    return passed ? 0 : 1;
}
