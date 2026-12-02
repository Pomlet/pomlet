#include "StaticCode.h"
#include "pinneddiskrep.h"
#include <unistd.h>
#include <cstdlib>

using namespace Security;
using namespace Security::CodeSigning;

// Linked only into the disposable test cohort, never the normal framework.
extern "C" OSStatus pomletCreatePinnedSigningCode(int descriptor, SecStaticCodeRef *result) {
    if (!result || !getenv("POMLET_OWNED_CACHE_PREFIX")
        || access("/private/var/db/pomlet-owned-cache-marker", F_OK)) return errSecParam;
    *result = nullptr;
    try {
        RefPointer<DiskRep> original = DiskRep::bestGuess("/private/var/db/pomlet-owned-word.app");
        RefPointer<DiskRep> pinned = new PinnedDiskRep(original, descriptor);
        pinned->fd().seek(23);
        *result = (new SecStaticCode(pinned))->handle();
        return errSecSuccess;
    } catch (const CommonError &error) {
        return error.osStatus();
    } catch (...) {
        return errSecInternalError;
    }
}

extern "C" int pomletPinnedSigningOffsetPreserved(SecStaticCodeRef code) {
    try {
        PinnedDiskRep *pinned = PinnedDiskRep::find(SecStaticCode::required(code)->diskRep());
        return pinned && pinned->fd().seek(0, SEEK_CUR) == 23;
    } catch (...) {
        return 0;
    }
}

extern "C" OSStatus pomletResetPinnedSigningCode(SecStaticCodeRef code) {
    try {
        SecStaticCode *value = SecStaticCode::required(code);
        if (!PinnedDiskRep::find(value->diskRep())) return errSecParam;
        value->resetValidity();
        return errSecSuccess;
    } catch (const CommonError &error) {
        return error.osStatus();
    } catch (...) {
        return errSecInternalError;
    }
}
