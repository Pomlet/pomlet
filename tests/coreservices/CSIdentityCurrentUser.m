#import <CoreServices/CoreServices.h>
#ifdef LINK_COLLABORATION
#import <Collaboration/Collaboration.h>
#endif
#include <assert.h>
#include <dlfcn.h>
#include <errno.h>
#include <membership.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

int main(void)
{
    void *core = dlopen("/System/Library/Frameworks/CoreServices.framework/Versions/A/CoreServices", RTLD_LAZY);
    void *collaboration = dlopen("/System/Library/Frameworks/Collaboration.framework/Versions/A/Collaboration", RTLD_LAZY);
    assert(core != NULL && collaboration != NULL);
    const char *symbols[] = { "CSIdentityQueryCreateForCurrentUser", "CSIdentityQueryExecute", "CSIdentityQueryCopyResults", "CSIdentityGetUUID" };
    for (unsigned i = 0; i < sizeof(symbols) / sizeof(symbols[0]); ++i) {
        void *fromCore = dlsym(core, symbols[i]);
        assert(fromCore != NULL && fromCore == dlsym(collaboration, symbols[i]));
    }

    uuid_t expected;
    assert(mbr_uid_to_uuid(getuid(), expected) == 0);
    CFUUIDBytes expectedBytes;
    memcpy(&expectedBytes, expected, sizeof(expectedBytes));
    CFUUIDRef expectedUUID = CFUUIDCreateFromUUIDBytes(NULL, expectedBytes);
    assert(expectedUUID != NULL);
    for (unsigned i = 0; i < 16; ++i) {
        CSIdentityQueryRef query = CSIdentityQueryCreateForCurrentUser(NULL);
        assert(query != NULL);
        CFErrorRef error = (CFErrorRef)expectedUUID;
        assert(CSIdentityQueryExecute(query, 0, &error) && error == NULL);
        assert(CSIdentityQueryExecute(query, kCSIdentityQueryIncludeHiddenIdentities, NULL));
        assert(!CSIdentityQueryExecute(query, kCSIdentityQueryGenerateUpdateEvents, &error));
        assert(error != NULL && CFErrorGetCode(error) == ENOTSUP);
        CFRelease(error);
        error = NULL;
        assert(!CSIdentityQueryExecute(query, (CFOptionFlags)0x80, &error));
        assert(error != NULL && CFErrorGetCode(error) == ENOTSUP);
        CFRelease(error);
        CFArrayRef results = CSIdentityQueryCopyResults(query);
        assert(results != NULL && CFArrayGetCount(results) == 1);
        CSIdentityRef identity = (CSIdentityRef)CFRetain(CFArrayGetValueAtIndex(results, 0));
        CFRelease(query);
        CFRelease(results);
        CFUUIDRef uuid = CSIdentityGetUUID(identity);
        assert(uuid != NULL && CFEqual(uuid, expectedUUID));
        CFUUIDRef retainedUUID = CFRetain(uuid);
        CFRelease(identity);
        assert(CFEqual(retainedUUID, expectedUUID));
        CFRelease(retainedUUID);
    }

    CFErrorRef error = NULL;
    assert(!CSIdentityQueryExecute(NULL, 0, &error));
    assert(error != NULL && CFErrorGetCode(error) == EINVAL);
    CFRelease(error);
    assert(CSIdentityQueryCopyResults(NULL) == NULL);
    assert(CSIdentityGetUUID(NULL) == NULL);
    CFRelease(expectedUUID);
    dlclose(collaboration);
    dlclose(core);
    puts("PASS: canonical SDK CSIdentity ABI, stable existing UID mapping, reexports and owned lifetimes");
    return 0;
}
