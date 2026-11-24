#import <Foundation/Foundation.h>
#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

static void checkBytes(NSData *data, NSUInteger start, NSUInteger end, unsigned char value)
{
    const unsigned char *bytes = [data bytes];
    for (NSUInteger i = start; i < end; i++) {
        if (bytes[i] != value) {
            fprintf(stderr, "byte %lu: expected %u, got %u\n", (unsigned long)i, value, bytes[i]);
            abort();
        }
    }
}

static void checkZeroGrowth(void)
{
    NSMutableData *data = [[NSMutableData alloc] initWithCapacity:64];
    [data setLength:32];
    memset([data mutableBytes], 0xA5, 32);
    [data setLength:8];
    [data setLength:16];
    checkBytes(data, 0, 8, 0xA5);
    checkBytes(data, 8, 16, 0);

    [data appendBytes:"abcd" length:4];
    [data setLength:96];
    checkBytes(data, 8, 16, 0);
    assert(memcmp((const char *)[data bytes] + 16, "abcd", 4) == 0);
    checkBytes(data, 20, 96, 0);

    memset([data mutableBytes], 0x5A, 96);
    [data setLength:4];
    [data setLength:96];
    checkBytes(data, 0, 4, 0x5A);
    checkBytes(data, 4, 96, 0);
    [data release];
}

static void checkOverflow(void)
{
    // Darling's concrete storage currently has a 2 GiB limit; test this mode
    // separately from the public-behavior oracle run on macOS.
    NSMutableData *data = [[NSMutableData alloc] initWithBytes:"abc" length:3];
    const void *bytes = [data bytes];
    const NSUInteger invalidLengths[] = {0x80000000ULL, (NSUInteger)UINT32_MAX + 1};
    for (unsigned i = 0; i < sizeof(invalidLengths) / sizeof(invalidLengths[0]); i++) {
        BOOL caught = NO;
        @try {
            [data setLength:invalidLengths[i]];
        } @catch (NSException *exception) {
            caught = YES;
        }
        assert(caught && [data length] == 3 && [data bytes] == bytes);
        assert(memcmp([data bytes], "abc", 3) == 0);
    }

    const NSUInteger invalidAppends[] = {UINT32_MAX, NSUIntegerMax};
    for (unsigned i = 0; i < sizeof(invalidAppends) / sizeof(invalidAppends[0]); i++) {
        BOOL caught = NO;
        @try {
            [data appendBytes:"x" length:invalidAppends[i]];
        } @catch (NSException *exception) {
            caught = YES;
        }
        assert(caught && [data length] == 3 && [data bytes] == bytes);
        assert(memcmp([data bytes], "abc", 3) == 0);
    }

    BOOL caught = NO;
    @try {
        [data increaseLengthBy:UINT32_MAX];
    } @catch (NSException *exception) {
        caught = YES;
    }
    assert(caught && [data length] == 3 && [data bytes] == bytes);
    assert(memcmp([data bytes], "abc", 3) == 0);
    [data release];
}

static void checkSelfAppend(void)
{
    NSMutableData *data = [[NSMutableData alloc] initWithBytes:"abcdefgh" length:8];
    for (unsigned i = 0; i < 14; i++) {
        [data appendData:data];
    }
    assert([data length] == (8U << 14));
    const char *bytes = [data bytes];
    for (NSUInteger i = 0; i < [data length]; i += 8) {
        assert(memcmp(bytes + i, "abcdefgh", 8) == 0);
    }

    [data appendBytes:(const char *)[data bytes] + 2 length:4];
    assert(memcmp((const char *)[data bytes] + [data length] - 4, "cdef", 4) == 0);
    [data release];
}

static void benchmark(void)
{
    enum { chunkSize = 4096, chunkCount = 4096 };
    unsigned char chunk[chunkSize];
    for (unsigned i = 0; i < chunkSize; i++) {
        chunk[i] = i % 251;
    }

    NSMutableData *data = [[NSMutableData alloc] initWithCapacity:0];
    clock_t start = clock();
    for (unsigned i = 0; i < chunkCount; i++) {
        [data appendBytes:chunk length:sizeof(chunk)];
    }
    double seconds = (double)(clock() - start) / CLOCKS_PER_SEC;
    assert([data length] == (NSUInteger)chunkSize * chunkCount);
    const unsigned char *bytes = [data bytes];
    for (unsigned i = 0; i < chunkCount; i++) {
        assert(memcmp(bytes + (NSUInteger)i * chunkSize, chunk, chunkSize) == 0);
    }
    printf("append bytes=%lu chunks=%u CPU_seconds=%.6f exact_bytes=PASS\n",
            (unsigned long)[data length], chunkCount, seconds);
    [data release];
}

int main(int argc, char **argv)
{
    @autoreleasepool {
        if (argc > 1 && strcmp(argv[1], "benchmark") == 0) {
            benchmark();
            return 0;
        }

        if (argc > 1 && strcmp(argv[1], "overflow") == 0) {
            checkOverflow();
            puts("MutableDataGrowth overflow PASS");
            return 0;
        }

        checkZeroGrowth();
        checkSelfAppend();
        puts("MutableDataGrowth PASS");
    }
    return 0;
}
