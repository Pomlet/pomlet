#include <Accelerate/Accelerate.h>
#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    uint8_t sourcePixels[36], destinationPixels[48];
    memset(sourcePixels, 0xc3, sizeof(sourcePixels));
    memset(destinationPixels, 0xa5, sizeof(destinationPixels));
    for (unsigned row = 0; row < 3; ++row)
        for (unsigned column = 0; column < 2; ++column)
            for (unsigned channel = 0; channel < 4; ++channel)
                sourcePixels[row * 12 + column * 4 + channel] = 1 + row * 32 + column * 8 + channel;
    uint8_t saved[sizeof(sourcePixels)];
    memcpy(saved, sourcePixels, sizeof(saved));
    vImage_Buffer source = {sourcePixels, 3, 2, 12};
    vImage_Buffer destination = {destinationPixels, 3, 2, 16};
    assert(vImageVerticalReflect_ARGB8888(&source, &destination, kvImageNoFlags) == kvImageNoError);
    assert(memcmp(saved, sourcePixels, sizeof(saved)) == 0);
    for (unsigned row = 0; row < 3; ++row) {
        assert(memcmp(destinationPixels + row * 16, sourcePixels + (2 - row) * 12, 8) == 0);
        for (unsigned index = 8; index < 16; ++index) assert(destinationPixels[row * 16 + index] == 0xa5);
    }
    assert(vImageVerticalReflect_ARGB8888(&source, &source, kvImageNoFlags) == kvImageOutOfPlaceOperationRequired);
    assert(memcmp(saved, sourcePixels, sizeof(saved)) == 0);
    vImage_Buffer overlap = {sourcePixels + 4, 3, 2, 8};
    assert(vImageVerticalReflect_ARGB8888(&source, &overlap, kvImageNoFlags) == kvImageOutOfPlaceOperationRequired);
    assert(memcmp(saved, sourcePixels, sizeof(saved)) == 0);
    puts("VERTICAL REFLECT PASS asymmetric-2x3 distinct-strides padding inplace-rejected overlap-rejected");
    return 0;
}
