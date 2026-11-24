#include <assert.h>
#include <dlfcn.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <time.h>
#include <unistd.h>

typedef void *(*Copy)(void *, const void *, size_t);

static unsigned char pattern(size_t index)
{
    return (index * 37 + index / 17) % 251;
}

static void check(Copy copy, size_t source, size_t destination, size_t length)
{
    unsigned char actual[1024], expected[1024], original[1024];
    assert(source + length <= sizeof(actual));
    assert(destination + length <= sizeof(actual));
    for (size_t i = 0; i < sizeof(actual); ++i)
        actual[i] = expected[i] = original[i] = pattern(i);
    for (size_t i = 0; i < length; ++i)
        expected[destination + i] = original[source + i];

    assert(copy(actual + destination, actual + source, length) == actual + destination);
    assert(memcmp(actual, expected, sizeof(actual)) == 0);
}

static void guardPages(Copy copy)
{
    size_t page = getpagesize();
    unsigned char *source = mmap(NULL, 3 * page, PROT_NONE, MAP_PRIVATE | MAP_ANON, -1, 0);
    unsigned char *destination = mmap(NULL, 3 * page, PROT_NONE, MAP_PRIVATE | MAP_ANON, -1, 0);
    assert(source != MAP_FAILED && destination != MAP_FAILED);
    assert(mprotect(source + page, page, PROT_READ | PROT_WRITE) == 0);
    assert(mprotect(destination + page, page, PROT_READ | PROT_WRITE) == 0);
    for (size_t i = 0; i < page; ++i)
        source[page + i] = pattern(i);
    assert(mprotect(source + page, page, PROT_READ) == 0);

    const size_t lengths[] = {0, 1, 7, 8, 9, 15, 16, 17, 31, 32, 33, 63, 64, 65, 255, 256, 257};
    for (size_t i = 0; i < sizeof(lengths) / sizeof(lengths[0]); ++i) {
        size_t length = lengths[i];
        for (unsigned edges = 0; edges < 4; ++edges) {
            const unsigned char *s = source + ((edges & 1) ? 2 * page - length : page);
            unsigned char *d = destination + ((edges & 2) ? 2 * page - length : page);
            assert(copy(d, s, length) == d);
            for (size_t j = 0; j < length; ++j)
                assert(d[j] == s[j]);
        }
    }
    assert(copy(destination, source, 0) == destination);
    assert(munmap(source, 3 * page) == 0);
    assert(munmap(destination, 3 * page) == 0);
}

static void largeOverlap(Copy copy)
{
    const size_t length = 65536;
    unsigned char *bytes = malloc(length + 256);
    assert(bytes != NULL);
    const size_t shifts[] = {1, 7, 8, 15, 16, 17, 31, 32, 33, 63, 64, 65, 127, 128, 129};
    for (size_t n = 0; n < sizeof(shifts) / sizeof(shifts[0]); ++n) {
        for (unsigned direction = 0; direction < 2; ++direction) {
            size_t source = direction ? shifts[n] : 0;
            size_t destination = direction ? 0 : shifts[n];
            for (size_t i = 0; i < length + 256; ++i)
                bytes[i] = pattern(i);
            assert(copy(bytes + destination, bytes + source, length) == bytes + destination);
            for (size_t i = 0; i < length + 256; ++i) {
                size_t original = i >= destination && i - destination < length
                        ? source + i - destination : i;
                assert(bytes[i] == pattern(original));
            }
        }
    }
    free(bytes);
}

static double cpuSeconds(void)
{
    struct timespec time;
    assert(clock_gettime(CLOCK_PROCESS_CPUTIME_ID, &time) == 0);
    return time.tv_sec + time.tv_nsec / 1e9;
}

int main(void)
{
    Copy copy = (Copy)dlsym(RTLD_DEFAULT, "_platform_memmove");
    assert(copy != NULL);
    const size_t lengths[] = {0, 1, 2, 3, 7, 8, 9, 15, 16, 17, 31, 32, 33, 63, 64, 65, 127, 128, 129, 255, 256, 257};
    for (size_t source = 0; source < 32; ++source) {
        for (size_t destination = 0; destination < 32; ++destination) {
            for (size_t i = 0; i < sizeof(lengths) / sizeof(lengths[0]); ++i) {
                check(copy, 192 + source, 192 + destination, lengths[i]);
                check(copy, source, 512 + destination, lengths[i]);
                check(copy, 512 + source, destination, lengths[i]);
            }
        }
    }
    guardPages(copy);
    largeOverlap(copy);

    const size_t size = 4 * 1024 * 1024;
    unsigned char *source = malloc(size + 32), *destination = malloc(size + 32);
    assert(source != NULL && destination != NULL);
    for (size_t i = 0; i < size + 32; ++i)
        source[i] = pattern(i);
    double start = cpuSeconds();
    for (unsigned i = 0; i < 16; ++i)
        assert(copy(destination + 3, source + 1, size) == destination + 3);
    double elapsed = cpuSeconds() - start;
    assert(memcmp(destination + 3, source + 1, size) == 0);
    Dl_info provider;
    assert(dladdr((void *)copy, &provider) != 0);
    printf("PLATFORM COPY PASS overlap+alignment+guards provider=%s unaligned64MiBCpu=%.6f\n",
           provider.dli_fname, elapsed);
    free(source);
    free(destination);
}
