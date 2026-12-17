#ifndef CARBONCORE_OSUTILS_H
#define CARBONCORE_OSUTILS_H
#include <MacTypes.h>
#include <CoreFoundation/CFString.h>

#ifdef __cplusplus
extern "C" {
#endif

CFStringRef CSCopyMachineName(void);
UInt32 TickCount(void);

#ifdef __cplusplus
}
#endif

#endif
