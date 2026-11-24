#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

static NSBitmapImageRep *bitmap(NSUInteger width, NSUInteger height,
                               NSBitmapFormat format)
{
    NSUInteger stride = width * 4 + 16;
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc]
        initWithBitmapDataPlanes:NULL pixelsWide:width pixelsHigh:height
        bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO
        colorSpaceName:NSDeviceRGBColorSpace bitmapFormat:format
        bytesPerRow:stride bitsPerPixel:32];
    assert(rep != nil);

    for (NSUInteger y = 0; y < height; ++y) {
        unsigned char *row = rep.bitmapData + y * stride;
        for (NSUInteger x = 0; x < width; ++x) {
            unsigned char a = (x * 7 + y * 13) % 256;
            unsigned char r = a / 2, g = a / 3, b = a / 4;
            if (format & NSBitmapFormatAlphaFirst) {
                if (format & NSBitmapFormatThirtyTwoBitLittleEndian) {
                    row[0] = b; row[1] = g; row[2] = r; row[3] = a;
                } else {
                    row[0] = a; row[1] = r; row[2] = g; row[3] = b;
                }
            } else {
                row[0] = r; row[1] = g; row[2] = b; row[3] = a;
            }
            row += 4;
        }
        // Padding is deliberately different from the pixel content.
        memset(row, 0xD7, 16);
    }
    return [rep autorelease];
}

static double cpuTime(void)
{
    struct timespec ts;
    assert(clock_gettime(CLOCK_PROCESS_CPUTIME_ID, &ts) == 0);
    return ts.tv_sec + ts.tv_nsec / 1e9;
}

int main(void)
{
    @autoreleasepool {
        NSImage *rgba = [[[NSImage alloc] initWithSize:NSMakeSize(16, 16)] autorelease];
        NSImage *bgra = [[[NSImage alloc] initWithSize:NSMakeSize(16, 16)] autorelease];
        const NSUInteger dimensions[][2] = {
            {16, 16}, {32, 32}, {64, 64}, {128, 128},
            {256, 256}, {512, 512}, {1024, 1024}, {263, 53}
        };
        for (unsigned i = 0; i < sizeof(dimensions) / sizeof(dimensions[0]); ++i) {
            NSUInteger width = dimensions[i][0], height = dimensions[i][1];
            NSBitmapImageRep *plain = bitmap(width, height, 0);
            NSBitmapImageRep *first = bitmap(width, height, NSBitmapFormatAlphaFirst);
            NSBitmapImageRep *little = bitmap(width, height,
                NSBitmapFormatAlphaFirst | NSBitmapFormatThirtyTwoBitLittleEndian);
            NSBitmapImageRep *big = bitmap(width, height,
                NSBitmapFormatAlphaFirst | NSBitmapFormatThirtyTwoBitBigEndian);
            NSBitmapImageRep *roundTrip = [[[NSBitmapImageRep alloc]
                initWithCGImage:little.CGImage] autorelease];
            assert(roundTrip.bitmapFormat & NSBitmapFormatThirtyTwoBitLittleEndian);
            NSData *expected = first.TIFFRepresentation;
            assert(expected.length > width * height * 4);
            assert([plain.TIFFRepresentation isEqualToData:expected]);
            assert([little.TIFFRepresentation isEqualToData:expected]);
            assert([big.TIFFRepresentation isEqualToData:expected]);
            [rgba addRepresentation:plain];
            [bgra addRepresentation:little];
        }
        NSData *expected = bgra.TIFFRepresentation;
        assert([rgba.TIFFRepresentation isEqualToData:expected]);

        double start = cpuTime();
        for (unsigned i = 0; i < 12; ++i) {
            @autoreleasepool {
                assert([rgba.TIFFRepresentation isEqualToData:expected]);
            }
        }
        double elapsed = cpuTime() - start;

        NSImage *decoded = [[[NSImage alloc] initWithData:expected] autorelease];
        assert(decoded.representations.count == rgba.representations.count);
        NSData *decodedExpected = decoded.TIFFRepresentation;
        start = cpuTime();
        for (unsigned i = 0; i < 12; ++i) {
            @autoreleasepool {
                NSImage *copy = [decoded copy];
                copy.size = NSMakeSize(96, 96);
                assert([copy.TIFFRepresentation isEqualToData:decodedExpected]);
                [copy release];
            }
        }
        double decodedElapsed = cpuTime() - start;

        NSBitmapImageRep *first = decoded.representations.firstObject;
        NSBitmapImageRep *snapshot = [first copy];
        NSData *snapshotExpected = snapshot.TIFFRepresentation;
        unsigned char *plane = first.bitmapData;
        size_t offset = first.bytesPerRow + 4;
        memset(plane + offset, 255, 4);
        NSData *white = decoded.TIFFRepresentation;
        assert(![white isEqualToData:decodedExpected]);
        memset(plane + offset, 0, 4);
        assert(![decoded.TIFFRepresentation isEqualToData:white]);
        assert([snapshot.TIFFRepresentation isEqualToData:snapshotExpected]);
        [snapshot release];

        const unsigned char *bytes = expected.bytes;
        uint64_t hash = UINT64_C(14695981039346656037);
        for (NSUInteger i = 0; i < expected.length; ++i)
            hash = (hash ^ bytes[i]) * UINT64_C(1099511628211);

        printf("TIFF ROW EXPORT PASS padded RGBA/ARGB/BGRA and multipage output; bytes=%lu fnv=%016llx cpu=%.6f decoded_cpu=%.6f\n",
            (unsigned long)expected.length, (unsigned long long)hash, elapsed, decodedElapsed);
    }
    return 0;
}
