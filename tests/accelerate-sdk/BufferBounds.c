#include <Accelerate/Accelerate.h>
#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    uint8_t input[32], output[32], saved[32];
    memset(input, 0x73, sizeof(input)); memset(output, 0xa5, sizeof(output));
    memcpy(saved, output, sizeof(output));
    vImage_Buffer source = {input, 2, SIZE_MAX / 4 + 1, 8};
    vImage_Buffer destination = {output, 2, SIZE_MAX / 4 + 1, 8};
    assert(vImagePremultiplyData_RGBA8888(&source, &destination, kvImageNoFlags) == kvImageInvalidParameter);
    assert(memcmp(saved, output, sizeof(output)) == 0);
    source = (vImage_Buffer){input, SIZE_MAX, 2, 8};
    destination = (vImage_Buffer){output, SIZE_MAX, 2, 8};
    assert(vImageUnpremultiplyData_RGBA8888(&source, &destination, kvImageNoFlags) == kvImageInvalidParameter);
    assert(memcmp(saved, output, sizeof(output)) == 0);
    vImagePixelCount bins[4][256];
    vImagePixelCount *histogram[4] = {bins[0], bins[1], bins[2], bins[3]};
    memset(bins, 0xa5, sizeof(bins));
    assert(vImageHistogramCalculation_ARGB8888(&source, histogram, kvImageNoFlags) == kvImageInvalidParameter);
    const unsigned char *bytes = (const unsigned char *)bins;
    for (size_t index = 0; index < sizeof(bins); ++index) assert(bytes[index] == 0xa5);
    puts("BUFFER BOUNDS PASS width-overflow row-extent-overflow histogram-unchanged");
    return 0;
}
