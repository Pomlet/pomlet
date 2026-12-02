#ifndef POMLET_OSSERVICES_CSIDENTITYQUERY_H
#define POMLET_OSSERVICES_CSIDENTITYQUERY_H

#include <OSServices/CSIdentity.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef const struct __CSIdentityQuery *CSIdentityQueryRef;
typedef CFOptionFlags CSIdentityQueryFlags;

enum {
    kCSIdentityQueryGenerateUpdateEvents = 0x0001,
    kCSIdentityQueryIncludeHiddenIdentities = 0x0002,
};

CSIdentityQueryRef CSIdentityQueryCreateForCurrentUser(CFAllocatorRef allocator);
Boolean CSIdentityQueryExecute(CSIdentityQueryRef query, CSIdentityQueryFlags flags,
                              CFErrorRef *error);
CFArrayRef CSIdentityQueryCopyResults(CSIdentityQueryRef query);

#ifdef __cplusplus
}
#endif

#endif
