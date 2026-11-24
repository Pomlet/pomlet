#include <OSServices/CSIdentityQuery.h>
#include <errno.h>
#include <membership.h>
#include <string.h>
#include <unistd.h>

/* This provider supports the synchronous current-user query only. UUIDs come
 * from Libinfo's existing UID mapping, including its compatibility fallback. */
CSIdentityQueryRef CSIdentityQueryCreateForCurrentUser(CFAllocatorRef allocator)
{
    uuid_t bytes;
    if (mbr_uid_to_uuid(getuid(), bytes) != 0)
        return NULL;

    CFUUIDBytes uuidBytes;
    memcpy(&uuidBytes, bytes, sizeof(uuidBytes));
    CFUUIDRef uuid = CFUUIDCreateFromUUIDBytes(allocator, uuidBytes);
    if (uuid == NULL)
        return NULL;

    const void *identityKeys[] = { CFSTR("uuid") };
    const void *identityValues[] = { uuid };
    CFDictionaryRef identity = CFDictionaryCreate(allocator, identityKeys,
        identityValues, 1, &kCFTypeDictionaryKeyCallBacks,
        &kCFTypeDictionaryValueCallBacks);
    CFRelease(uuid);
    if (identity == NULL)
        return NULL;

    const void *identities[] = { identity };
    CFArrayRef results = CFArrayCreate(allocator, identities, 1,
                                      &kCFTypeArrayCallBacks);
    CFRelease(identity);
    if (results == NULL)
        return NULL;

    const void *queryKeys[] = { CFSTR("results") };
    const void *queryValues[] = { results };
    CFDictionaryRef query = CFDictionaryCreate(allocator, queryKeys,
        queryValues, 1, &kCFTypeDictionaryKeyCallBacks,
        &kCFTypeDictionaryValueCallBacks);
    CFRelease(results);
    return (CSIdentityQueryRef)query;
}

Boolean CSIdentityQueryExecute(CSIdentityQueryRef query, CSIdentityQueryFlags flags,
                              CFErrorRef *error)
{
    if (error != NULL)
        *error = NULL;

    int failure = 0;
    if (query == NULL || CFGetTypeID(query) != CFDictionaryGetTypeID())
        failure = EINVAL;
    else if ((flags & ~((CSIdentityQueryFlags)kCSIdentityQueryIncludeHiddenIdentities)) != 0)
        failure = ENOTSUP;

    if (failure != 0) {
        if (error != NULL)
            *error = CFErrorCreate(kCFAllocatorDefault, kCFErrorDomainPOSIX,
                                  failure, NULL);
        return false;
    }

    return true;
}

CFArrayRef CSIdentityQueryCopyResults(CSIdentityQueryRef query)
{
    if (query == NULL || CFGetTypeID(query) != CFDictionaryGetTypeID())
        return NULL;

    CFArrayRef results = CFDictionaryGetValue((CFDictionaryRef)query,
                                            CFSTR("results"));
    return results != NULL ? CFRetain(results) : NULL;
}

CFUUIDRef CSIdentityGetUUID(CSIdentityRef identity)
{
    if (identity == NULL || CFGetTypeID(identity) != CFDictionaryGetTypeID())
        return NULL;

    return CFDictionaryGetValue((CFDictionaryRef)identity, CFSTR("uuid"));
}
