// PushSymbolicHotKeyMode, PopSymbolicHotKeyMode and GetSymbolicHotKeyMode (HIToolbox): the
// process keeps a stack of mode requests, the top one is the mode in use, removing a request
// below the top leaves the mode alone, and an empty stack means all hot keys are enabled.
// Every push returns a token, whether or not the mode can take effect.
#include <Carbon/Carbon.h>
#include <stdio.h>

static int failures;
#define CHECK(cond) do { if (!(cond)) { printf("FAIL: %s\n", #cond); failures++; } else printf("PASS: %s\n", #cond); } while (0)

int main(void) {
    CHECK(GetSymbolicHotKeyMode() == kHIHotKeyModeAllEnabled);

    void *disabled = PushSymbolicHotKeyMode(kHIHotKeyModeAllDisabled);
    CHECK(disabled != NULL);
    CHECK(GetSymbolicHotKeyMode() == kHIHotKeyModeAllDisabled);

    void *universal = PushSymbolicHotKeyMode(kHIHotKeyModeAllDisabledExceptUniversalAccess);
    CHECK(universal != NULL && universal != disabled);
    CHECK(GetSymbolicHotKeyMode() == kHIHotKeyModeAllDisabledExceptUniversalAccess);

    // A request below the top: the mode in use stays.
    PopSymbolicHotKeyMode(disabled);
    CHECK(GetSymbolicHotKeyMode() == kHIHotKeyModeAllDisabledExceptUniversalAccess);

    PopSymbolicHotKeyMode(universal);
    CHECK(GetSymbolicHotKeyMode() == kHIHotKeyModeAllEnabled);

    // An enabling request on top of a disabling one.
    disabled = PushSymbolicHotKeyMode(kHIHotKeyModeAllDisabled);
    void *enabled = PushSymbolicHotKeyMode(kHIHotKeyModeAllEnabled);
    CHECK(enabled != NULL);
    CHECK(GetSymbolicHotKeyMode() == kHIHotKeyModeAllEnabled);
    PopSymbolicHotKeyMode(enabled);
    CHECK(GetSymbolicHotKeyMode() == kHIHotKeyModeAllDisabled);
    PopSymbolicHotKeyMode(disabled);
    CHECK(GetSymbolicHotKeyMode() == kHIHotKeyModeAllEnabled);

    return failures != 0;
}
