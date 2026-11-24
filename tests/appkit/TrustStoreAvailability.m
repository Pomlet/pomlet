#import <CoreFoundation/CoreFoundation.h>
#import <Security/Security.h>
#include <dlfcn.h>
#include <inttypes.h>
#include <stdio.h>
#include <unistd.h>

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    SecTrustGetTypeID();
    uint64_t (*getVersion)(CFErrorRef *) = dlsym(RTLD_DEFAULT, "SecTrustGetTrustStoreVersionNumber");
    if (!getVersion) {
        puts("TRUST STORE version API unavailable");
        return 2;
    }

    printf("TRUST STORE request uid=%u\n", getuid());
    alarm(8);
    CFErrorRef error = NULL;
    uint64_t version = getVersion(&error);
    alarm(0);
    printf("TRUST STORE reply version=%" PRIu64 " error=%ld\n", version, error ? (long)CFErrorGetCode(error) : 0);
    BOOL valid = version > 0 && error == NULL;
    if (error)
        CFRelease(error);
    return valid ? 0 : 1;
}
