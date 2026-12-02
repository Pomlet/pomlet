#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>

#ifndef POMLET_NATIVE
#include <platform/string.h>
static size_t dispatches;

void *_platform_memmove(void *destination, const void *source, size_t length) {
    dispatches++;
    unsigned char *to = destination;
    const unsigned char *from = source;

    for (size_t index = 0; index < length; index++) {
        to[index] = from[index];
    }
    return destination;
}
#endif

static void require(int result, const char *message) {
    if (!result) {
        fprintf(stderr, "FAIL %s\n", message);
        exit(1);
    }
}

static void fill(void *destination, const void *pattern, size_t width, size_t length) {
#ifdef POMLET_NATIVE
    if (width == 4) memset_pattern4(destination, pattern, length);
    if (width == 8) memset_pattern8(destination, pattern, length);
    if (width == 16) memset_pattern16(destination, pattern, length);
#else
    if (width == 4) _platform_memset_pattern4(destination, pattern, length);
    if (width == 8) _platform_memset_pattern8(destination, pattern, length);
    if (width == 16) _platform_memset_pattern16(destination, pattern, length);
#endif
}

static void scalarSet(unsigned char *bytes, unsigned char value, size_t length) {
    for (size_t index = 0; index < length; index++) bytes[index] = value;
}

static void verify(const unsigned char *bytes, const unsigned char *pattern,
                   size_t width, size_t length) {
    for (size_t index = 0; index < length; index++) {
        require(bytes[index] == pattern[index % width], "pattern byte value");
    }
}

static void matrix(void) {
    unsigned char storage[160], source[48], saved[48];
    const size_t widths[] = {4, 8, 16};

    for (size_t index = 0; index < sizeof(source); index++) {
        source[index] = saved[index] = (unsigned char)(index * 37 + 11);
    }

    for (size_t which = 0; which < 3; which++) {
        size_t width = widths[which];

        for (size_t sourceOffset = 0; sourceOffset < 16; sourceOffset++) {
            for (size_t offset = 0; offset < 16; offset++) {
                for (size_t length = 0; length <= 65; length++) {
                    scalarSet(storage, 0xA5, sizeof(storage));
                    size_t start = 32 + offset;
                    fill(storage + start, source + sourceOffset, width, length);
                    verify(storage + start, source + sourceOffset, width, length);

                    for (size_t index = 0; index < sizeof(storage); index++) {
                        if (index < start || index >= start + length) {
                            require(storage[index] == 0xA5, "destination canary");
                        }
                    }
                    require(memcmp(source, saved, sizeof(source)) == 0,
                            "source pattern remains unchanged");
                }
            }
        }
    }
    puts("PASS pattern byte matrix, alignments and canaries");
}

static void guards(void) {
    size_t page = (size_t)sysconf(_SC_PAGESIZE);
    unsigned char *destination = mmap(NULL, page * 2, PROT_READ | PROT_WRITE,
                                     MAP_PRIVATE | MAP_ANON, -1, 0);
    unsigned char *source = mmap(NULL, page * 2, PROT_READ | PROT_WRITE,
                                MAP_PRIVATE | MAP_ANON, -1, 0);
    require(destination != MAP_FAILED && source != MAP_FAILED, "guard mappings");
    require(mprotect(destination + page, page, PROT_NONE) == 0 &&
            mprotect(source + page, page, PROT_NONE) == 0, "guard protection");
    const size_t widths[] = {4, 8, 16};
    const size_t lengths[] = {1, 3, 4, 7, 8, 15, 16, 17, 65, 255, 256, 257};

    for (size_t which = 0; which < 3; which++) {
        size_t width = widths[which];
        unsigned char *pattern = source + page - width;

        for (size_t index = 0; index < width; index++) {
            pattern[index] = (unsigned char)(index * 29 + 3);
        }
        for (size_t whichLength = 0; whichLength < 12; whichLength++) {
            size_t length = lengths[whichLength];
            scalarSet(destination, 0x69, page);
            fill(destination + page - length, pattern, width, length);
            verify(destination + page - length, pattern, width, length);
            require(destination[page - length - 1] == 0x69, "guard left canary");
        }
        printf("OWNED guard pattern%zu byte controls complete\n", width);
#ifndef POMLET_NATIVE
        dispatches = 0;
        fill(NULL, NULL, width, 0);
        require(dispatches == 0, "zero length avoids memmove dispatch");
#endif
#ifndef POMLET_NATIVE
        fill(destination + page, source + page, width, 0);
#else
        fill(destination + page, pattern, width, 0);
#endif
    }
    munmap(destination, page * 2);
    munmap(source, page * 2);
    puts("PASS source/destination guard pages and zero length");
}

static void large(void) {
    const size_t lengths[] = {4095, 4096, 4097, 4194304};
    const size_t widths[] = {4, 8, 16};
    unsigned char pattern[16];
    unsigned char *storage = malloc(4194304 + 32);
    require(storage != NULL, "large allocation");

    for (size_t index = 0; index < 16; index++) pattern[index] = index * 17 + 9;
    for (size_t which = 0; which < 3; which++) {
        for (size_t whichLength = 0; whichLength < 4; whichLength++) {
            size_t length = lengths[whichLength];
            scalarSet(storage, 0xB7, length + 32);
            fill(storage + 13, pattern, widths[which], length);
            verify(storage + 13, pattern, widths[which], length);
            require(storage[12] == 0xB7 && storage[length + 13] == 0xB7,
                    "large canaries");
        }
    }

    const int values[] = {0, 1, 127, 128, 255, 256, -1};
    for (size_t which = 0; which < 7; which++) {
        scalarSet(storage, 0xB7, 4097 + 32);
#ifdef POMLET_NATIVE
        void *result = memset(storage + 13, values[which], 4097);
#else
        void *result = _platform_memset(storage + 13, values[which], 4097);
#endif
        require(result == storage + 13, "ordinary memset return value");
        unsigned char expected = (unsigned char)values[which];
        verify(storage + 13, &expected, 1, 4097);
        require(storage[12] == 0xB7 && storage[4110] == 0xB7,
                "ordinary memset canaries");
    }
    free(storage);
    puts("PASS large and odd fills, ordinary memset byte conversion");
}

#ifndef POMLET_NATIVE
static void complexity(void) {
    unsigned char pattern[16] = {7};
    unsigned char *bytes = malloc(4194304);
    require(bytes != NULL, "complexity allocation");
    const size_t widths[] = {4, 8, 16};

    for (size_t which = 0; which < 3; which++) {
        size_t width = widths[which];
        size_t initialized = width, expected = 1;
        while (initialized < 4194304) {
            initialized *= 2;
            expected++;
        }
        dispatches = 0;
        fill(bytes, pattern, width, 4194304);
        printf("DISPATCH pattern%zu actual=%zu expected=%zu\n", width,
               dispatches, expected);
        require(dispatches == expected, "logarithmic memmove dispatch");
    }
    dispatches = 0;
    require(_platform_memset(bytes, 0, 4194304) == bytes,
            "large ordinary memset return value");
    require(dispatches == 21, "ordinary memset logarithmic dispatch");
    puts("DISPATCH ordinary memset actual=21 expected=21");
    free(bytes);
    puts("PASS logarithmic pattern and ordinary memset dispatch");
}
#endif

int main(int argc, char **argv) {
    setvbuf(stdout, NULL, _IONBF, 0);
    puts("OWNED beginning public pattern controls");
    matrix();
    guards();
    large();
#ifndef POMLET_NATIVE
    if (argc == 1 || strcmp(argv[1], "--bytes-only") != 0) complexity();
#else
    (void)argc;
    (void)argv;
#endif
    return 0;
}
