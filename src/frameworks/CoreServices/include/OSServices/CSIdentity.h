#ifndef POMLET_OSSERVICES_CSIDENTITY_H
#define POMLET_OSSERVICES_CSIDENTITY_H

#include <CoreFoundation/CoreFoundation.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef const struct __CSIdentity *CSIdentityRef;

CFUUIDRef CSIdentityGetUUID(CSIdentityRef identity);

#ifdef __cplusplus
}
#endif

#endif
