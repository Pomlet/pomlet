#include <CoreServices/CoreServices.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>
#include <stddef.h>

_Static_assert(offsetof(AEDesc, dataHandle) == 4, "AppleEvent data handle uses SDK packing");
_Static_assert(sizeof(AEDesc) == 4 + sizeof(void *), "AppleEvent descriptor uses SDK size");
_Static_assert(offsetof(AEKeyDesc, descContent) == 4, "AppleEvent keyed descriptor uses SDK packing");

int main(void)
{
    unsigned char payload[] = { 1, 2, 3, 4, 5 };
    AEDesc descriptor, duplicate;
    AEInitializeDesc(&descriptor);
    AEInitializeDesc(&duplicate);
    assert(AECreateDesc(typeData, payload, sizeof(payload), &descriptor) == noErr);
    payload[0] = 99;
    unsigned char guarded[10];
    memset(guarded, 0xA5, sizeof(guarded));
    unsigned char *bytes = guarded + 1;
    assert(AEGetDescDataSize(&descriptor) == 5);
    assert(AEGetDescData(&descriptor, bytes, 8) == noErr);
    assert(bytes[0] == 1 && bytes[4] == 5 && bytes[5] == 0xA5);
    assert(guarded[0] == 0xA5 && guarded[9] == 0xA5);
    assert(AEDuplicateDesc(&descriptor, &duplicate) == noErr);
    assert(AEDisposeDesc(&descriptor) == noErr);
    assert(descriptor.descriptorType == typeNull && descriptor.dataHandle == NULL);
    memset(bytes, 0, 8);
    assert(AEGetDescData(&duplicate, bytes, 2) == errAEBufferTooSmall);
    assert(bytes[0] == 1 && bytes[1] == 2 && bytes[2] == 0);
    assert(AEGetDescData(&duplicate, NULL, 1) == paramErr);
    assert(AECreateDesc(typeData, NULL, 1, &descriptor) == paramErr);
    assert(AECreateDesc(typeData, payload, -1, &descriptor) == paramErr);

    AEDataStorage originalStorage = duplicate.dataHandle;
    assert(AEDuplicateDesc(&duplicate, &duplicate) == paramErr);
    assert(AECoerceDesc(&duplicate, typeData, &duplicate) == paramErr);
    assert(duplicate.dataHandle == originalStorage && AEGetDescDataSize(&duplicate) == 5);
    struct {
        unsigned char before[2];
        AEDesc descriptor;
        unsigned char after[2];
    } coercion;
    memset(&coercion, 0xA5, sizeof(coercion));
    assert(AECoerceDesc(&duplicate, typeChar, &coercion.descriptor) == errAECoercionFail);
    assert(coercion.descriptor.descriptorType == typeNull && coercion.descriptor.dataHandle == NULL);
    assert(coercion.before[0] == 0xA5 && coercion.before[1] == 0xA5);
    assert(coercion.after[0] == 0xA5 && coercion.after[1] == 0xA5);
    assert(AECoerceDesc(&duplicate, typeData, &coercion.descriptor) == noErr);
    assert(coercion.descriptor.dataHandle != duplicate.dataHandle);
    assert(AEGetDescDataSize(&coercion.descriptor) == 5);
    assert(AEDisposeDesc(&coercion.descriptor) == noErr);
    coercion.descriptor.descriptorType = typeChar;
    assert(AECoerceDesc(NULL, typeData, &coercion.descriptor) == paramErr);
    assert(coercion.descriptor.descriptorType == typeNull && coercion.descriptor.dataHandle == NULL);
    assert(AEGetDescData(&duplicate, bytes, 8) == noErr && bytes[0] == 1);

    AEDesc container, specifier;
    AEInitializeDesc(&container);
    assert(AECreateDesc(typeNull, NULL, 0, &container) == noErr);
    for (unsigned dispose = 0; dispose < 2; ++dispose) {
        specifier.descriptorType = typeChar;
        specifier.dataHandle = NULL;
        assert(CreateObjSpecifier('docu', &container, formAbsolutePosition,
                                  &duplicate, dispose, &specifier) == unimpErr);
        assert(specifier.descriptorType == typeNull && specifier.dataHandle == NULL);
        assert(AEGetDescDataSize(&duplicate) == 5);
        assert(AEGetDescData(&duplicate, bytes, 8) == noErr);
    }
    assert(CreateObjSpecifier('docu', &container, formAbsolutePosition,
                              &duplicate, true, &duplicate) == paramErr);
    assert(AEGetDescDataSize(&duplicate) == 5);
    assert(CreateObjSpecifier('docu', NULL, formAbsolutePosition,
                              &duplicate, false, &specifier) == paramErr);
    assert(AEDisposeDesc(&duplicate) == noErr);
    assert(AEDisposeDesc(&container) == noErr);
    puts("PASS: SDK AppleEvent descriptor ownership and truthful unsupported object specifiers");
    return 0;
}
