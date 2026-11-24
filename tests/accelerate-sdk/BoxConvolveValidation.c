#include <Accelerate/Accelerate.h>
#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

static void reject(vImage_Buffer source, vImage_Buffer destination, vImage_Error expected) {
    uint8_t before[32];
    memcpy(before, destination.data, sizeof(before));
    vImage_Error status = vImageBoxConvolve_ARGB8888(&source, &destination,
            NULL, 0, 0, 3, 3, NULL, kvImageEdgeExtend);
    fprintf(stderr, "BOX INVALID expected=%ld actual=%ld\n", expected, status);
    assert(status == expected);
    assert(memcmp(before, destination.data, sizeof(before)) == 0);
}

int main(void) {
    uint8_t input[32], output[32];
    memset(input, 127, sizeof(input));
    memset(output, 0xa5, sizeof(output));
    vImage_Buffer source = {input, 2, 2, 8}, destination = {output, 2, 2, 8};
    vImage_Buffer invalid = source;
    invalid.width = 0;
    reject(invalid, destination, kvImageRoiLargerThanInputBuffer);
    invalid = source; invalid.height = 0;
    reject(invalid, destination, kvImageRoiLargerThanInputBuffer);
    invalid = source; invalid.rowBytes = 7;
    reject(invalid, destination, kvImageInvalidRowBytes);
    invalid = destination; invalid.rowBytes = 7;
    reject(source, invalid, kvImageInvalidRowBytes);
    invalid = source; invalid.width = SIZE_MAX;
    reject(invalid, destination, kvImageInvalidParameter);
    invalid = source; invalid.height = SIZE_MAX;
    reject(invalid, destination, kvImageInvalidParameter);
    invalid = destination; invalid.width = 3; invalid.rowBytes = 12;
    reject(source, invalid, kvImageRoiLargerThanInputBuffer);
    assert(vImageBoxConvolve_ARGB8888(&source, &destination, NULL, SIZE_MAX, 0,
            3, 3, NULL, kvImageEdgeExtend) == kvImageInvalidOffset_X);
    assert(vImageBoxConvolve_ARGB8888(&source, &destination, NULL, 0, SIZE_MAX,
            3, 3, NULL, kvImageEdgeExtend) == kvImageInvalidOffset_Y);
    assert(vImageBoxConvolve_ARGB8888(&source, &destination, NULL, 0, 0,
            2, 3, NULL, kvImageEdgeExtend) == kvImageInvalidKernelSize);
    vImage_Buffer sizingSource = source, sizingDestination = destination;
    sizingSource.data = sizingDestination.data = NULL;
    assert(vImageBoxConvolve_ARGB8888(&sizingSource, &sizingDestination, NULL, 0, 0,
            3, 3, NULL, kvImageEdgeExtend | kvImageGetTempBufferSize) >= 0);
    assert(vImageBoxConvolve_ARGB8888(&source, &destination, NULL, 0, 0,
            3, 3, NULL, kvImageEdgeExtend) == kvImageNoError);
    for (unsigned index = 0; index < 16; ++index) assert(output[index] == 127);
    for (unsigned index = 16; index < sizeof(output); ++index) assert(output[index] == 0xa5);
    puts("BOX CONVOLVE VALIDATION PASS invalid=10 sizing-null-data valid-pixels padding");
    return 0;
}
