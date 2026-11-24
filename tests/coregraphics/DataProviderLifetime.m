#import <CoreGraphics/CoreGraphics.h>
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static const unsigned char expected[] = {31, 63, 127, 255, 191, 95, 47, 255};

typedef struct {
    unsigned calls;
    const void *bytes;
    size_t length;
} ReleaseRecord;

static void releaseBytes(void *info, const void *bytes, size_t length) {
    ReleaseRecord *record = info;
    assert(record && bytes == record->bytes && length == record->length);
    assert(record->calls == 0);
    record->calls++;
    memset((void *)bytes, 0xa5, length);
    free((void *)bytes);
}

static CGDataProviderRef makeProvider(ReleaseRecord *record) {
    unsigned char *bytes = malloc(sizeof(expected));
    assert(bytes);
    memcpy(bytes, expected, sizeof(expected));
    record->bytes = bytes;
    record->length = sizeof(expected);
    CGDataProviderRef provider = CGDataProviderCreateWithData(record, bytes,
            sizeof(expected), releaseBytes);
    assert(provider && record->calls == 0);
    return provider;
}

static void checkCopy(CFDataRef data) {
    assert(data && CFDataGetLength(data) == sizeof(expected));
    assert(memcmp(CFDataGetBytePtr(data), expected, sizeof(expected)) == 0);
}

int main(void) {
    ReleaseRecord direct = {0};
    CGDataProviderRef provider = makeProvider(&direct);
    CFDataRef copied = CGDataProviderCopyData(provider);
    checkCopy(copied);
    CGDataProviderRetain(provider);
    CGDataProviderRelease(provider);
    assert(direct.calls == 0);
    CGDataProviderRelease(provider);
    assert(direct.calls <= 1);
    checkCopy(copied);

    CFRelease(copied);

    assert(direct.calls == 1);

    ReleaseRecord imageRecord = {0};
    provider = makeProvider(&imageRecord);
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    assert(rgb);
    CGImageRef image = CGImageCreate(2, 1, 8, 32, sizeof(expected), rgb,
            kCGImageAlphaPremultipliedLast, provider, NULL, false,
            kCGRenderingIntentDefault);
    assert(image);
    CGImageRef imageCopy = CGImageCreateCopy(image);
    assert(imageCopy);
    copied = CGDataProviderCopyData(provider);
    CGDataProviderRelease(provider);
    CGImageRelease(image);
    assert(imageRecord.calls == 0);
    CFDataRef imageData = CGDataProviderCopyData(CGImageGetDataProvider(imageCopy));
    checkCopy(imageData);
    CFRelease(imageData);
    CGImageRelease(imageCopy);
    assert(imageRecord.calls <= 1);
    checkCopy(copied);

    CFRelease(copied);

    assert(imageRecord.calls == 1);
    CGColorSpaceRelease(rgb);

    provider = CGDataProviderCreateWithData(NULL, expected, sizeof(expected), NULL);
    assert(provider);
    copied = CGDataProviderCopyData(provider);
    CGDataProviderRelease(provider);
    checkCopy(copied);
    CFRelease(copied);

    fprintf(stderr, "DATA PROVIDER LIFETIME PASS exact callback/retain/image-copy/independent CopyData/null callback\n");
    return 0;
}
