#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

static double seconds(clockid_t clock)
{
    struct timespec now;
    assert(clock_gettime(clock, &now) == 0);
    return now.tv_sec + now.tv_nsec / 1e9;
}

static void verify(const unsigned char *bytes, size_t size, unsigned char value)
{
    for (size_t i = 0; i < size; ++i)
        assert(bytes[i] == value);
}

int main(void)
{
    const size_t original = 3 * 1024 * 1024;
    const size_t grown = 7 * 1024 * 1024;
    const size_t shrunk = 1024 * 1024;
    double wall = 0, cpu = 0;
    unsigned moved = 0;

    // Live neighboring allocations make in-place growth less likely. Exercise
    // copies above malloc's VM-copy threshold, then shrink across that boundary.
    for (unsigned iteration = 0; iteration < 8; ++iteration) {
        unsigned char *buffers[4];
        for (unsigned i = 0; i < 4; ++i) {
            buffers[i] = malloc(original);
            assert(buffers[i] != NULL);
            memset(buffers[i], iteration * 4 + i, original);
        }

        for (unsigned i = 0; i < 4; ++i) {
            uintptr_t address = (uintptr_t)buffers[i];
            double startWall = seconds(CLOCK_MONOTONIC);
            double startCPU = seconds(CLOCK_PROCESS_CPUTIME_ID);
            buffers[i] = realloc(buffers[i], grown);
            cpu += seconds(CLOCK_PROCESS_CPUTIME_ID) - startCPU;
            wall += seconds(CLOCK_MONOTONIC) - startWall;
            assert(buffers[i] != NULL);
            moved += (uintptr_t)buffers[i] != address;
            verify(buffers[i], original, iteration * 4 + i);

            memset(buffers[i] + original, 0xa5, grown - original);
            verify(buffers[i] + original, grown - original, 0xa5);
            buffers[i] = realloc(buffers[i], shrunk);
            assert(buffers[i] != NULL);
            verify(buffers[i], shrunk, iteration * 4 + i);
        }

        for (unsigned i = 0; i < 4; ++i)
            free(buffers[i]);
    }

    printf("REALLOCATION COPY PASS 32 grow/shrink cycles; moved=%u wall=%.6f cpu=%.6f\n",
           moved, wall, cpu);
    return 0;
}
