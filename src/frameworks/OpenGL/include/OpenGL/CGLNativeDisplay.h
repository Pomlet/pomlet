#ifndef _CGL_NATIVE_DISPLAY_H_
#define _CGL_NATIVE_DISPLAY_H_

#include <OpenGL/OpenGL.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef void* CGLWindowRef;
typedef struct _CGLNativeDisplayRegistration* CGLNativeDisplayRegistration;

typedef struct {
    void* (*acquire)(void* info); // weak-safe retained owner, or NULL when dead
    void (*release)(void* owner); // may deallocate the owner; called outside registry locks
    void (*destroyInfo)(void* info);
} CGLNativeDisplayOwnerCallbacks;

// ownerInfo transfers only on success; registration itself holds no strong owner.
CGL_EXPORT CGLError CGLRegisterNativeDisplayWithOwner(void* nativeDisplay, void* ownerInfo,
        const CGLNativeDisplayOwnerCallbacks* callbacks, CGLNativeDisplayRegistration* registration);
// Only the native owner closes, after all handle leases retire; borrowed registrations
// and live leases reject termination. Call before unregister and native connection close.
CGL_EXPORT CGLError CGLCloseNativeDisplay(CGLNativeDisplayRegistration registration);

// Consumes the registration handle once; existing context/window leases survive.
CGL_EXPORT void CGLUnregisterNativeDisplay(CGLNativeDisplayRegistration registration);
CGL_EXPORT CGLError CGLRegisterNativeDisplay(void* nativeDisplay);

#ifdef __cplusplus
}
#endif

#endif
