#include <Accelerate/Accelerate.h>
#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    float input[20], output[20], saved[20];
    for (unsigned index = 0; index < 20; ++index) input[index] = index * 0.125f;
    for (unsigned index = 0; index < 20; ++index) output[index] = -123.0f;
    memcpy(saved, output, sizeof(saved));
    const float kernel = 0.25f;
    vImage_Buffer source = {input, 2, 2, 32}, destination = {output, 2, 2, 32};
    vImage_Buffer invalid = source;
    invalid.rowBytes = 31;
    assert(vImageDilate_ARGBFFFF(&invalid, &destination, 0, 0, &kernel, 1, 1,
                               kvImageNoFlags) == kvImageInvalidRowBytes);
    assert(memcmp(saved, output, sizeof(saved)) == 0);
    invalid = source; invalid.width = SIZE_MAX / 16 + 1;
    assert(vImageDilate_ARGBFFFF(&invalid, &destination, 0, 0, &kernel, 1, 1,
                               kvImageNoFlags) == kvImageInvalidParameter);
    assert(memcmp(saved, output, sizeof(saved)) == 0);
    invalid = source; invalid.height = SIZE_MAX;
    assert(vImageDilate_ARGBFFFF(&invalid, &destination, 0, 0, &kernel, 1, 1,
                               kvImageNoFlags) == kvImageInvalidParameter);
    assert(memcmp(saved, output, sizeof(saved)) == 0);
    assert(vImageDilate_ARGBFFFF(&source, &destination, SIZE_MAX, 0, &kernel, 1, 1,
                               kvImageNoFlags) == kvImageRoiLargerThanInputBuffer);
    assert(vImageDilate_ARGBFFFF(&source, &destination, 0, 0, &kernel, 1, 1,
                               kvImageNoFlags) == kvImageNoError);
    for (unsigned index = 0; index < 16; ++index) assert(output[index] == input[index] + kernel);
    for (unsigned index = 16; index < 20; ++index) assert(output[index] == saved[index]);
    puts("FLOAT BUFFER BOUNDS PASS invalid=4 nominal-finite-pixels unchanged-canaries");
    return 0;
}
