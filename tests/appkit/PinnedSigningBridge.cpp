#include "StaticCode.h"
#include "pinneddiskrep.h"
#include <unistd.h>
#include <cstdlib>

using namespace Security;
using namespace Security::CodeSigning;

// Linked only into the disposable test cohort, never the normal framework.
extern "C" OSStatus orielCreatePinnedSigningCode(int descriptor, SecStaticCodeRef *result) {
    if (!result || !getenv("ORIEL_OWNED_CACHE_PREFIX")
        || access("/private/var/db/oriel-owned-cache-marker", F_OK)) return errSecParam;
    *result = nullptr;
    try {
        RefPointer<DiskRep> original = DiskRep::bestGuess("/private/var/db/oriel-owned-word.app");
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

extern "C" int orielPinnedSigningOffsetPreserved(SecStaticCodeRef code) {
    try {
        PinnedDiskRep *pinned = PinnedDiskRep::find(SecStaticCode::required(code)->diskRep());
        return pinned && pinned->fd().seek(0, SEEK_CUR) == 23;
    } catch (...) {
        return 0;
    }
}

extern "C" OSStatus orielResetPinnedSigningCode(SecStaticCodeRef code) {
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
