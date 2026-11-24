#import <Foundation/Foundation.h>
#import <Onyx2D/O2Surface.h>
#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    @autoreleasepool {
        const size_t dimensions[][3] = {{5, 3, 28}, {257, 19, 0}, {1064, 850, 0}};
        O2ColorSpaceRef colorSpace = O2ColorSpaceCreateDeviceRGB();

        for (unsigned index = 0; index < 3; index++) {
            for (unsigned iteration = 0; iteration < 3; iteration++) {
                O2Surface *surface = [[O2Surface alloc] initWithBytes:NULL
                    width:dimensions[index][0] height:dimensions[index][1]
                    bitsPerComponent:8 bytesPerRow:dimensions[index][2]
                    colorSpace:colorSpace
                    bitmapInfo:kO2ImageAlphaPremultipliedFirst | kO2BitmapByteOrder32Host];
                assert(surface);
                uint8_t *bytes = O2SurfaceGetPixelBytes(surface);
                size_t length = O2SurfaceGetBytesPerRow(surface) * dimensions[index][1];
                assert(bytes && length > 0);

                for (size_t offset = 0; offset < length; offset++)
                    assert(bytes[offset] == 0);

                // Dirty the old allocation before release; the next must be fresh.
                memset(bytes, 0xa7, length);
                [surface release];
            }
        }
        O2ColorSpaceRelease(colorSpace);
    }
    puts("MASK SURFACE ZERO PASS allocations=9 padding=covered");
    return 0;
}
