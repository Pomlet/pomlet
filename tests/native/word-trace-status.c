#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <sys/prctl.h>
#include <unistd.h>

__attribute__((noinline)) int32_t owned_leaf(int32_t code) {
    return code;
}

__attribute__((noinline)) int32_t owned_outer(int32_t code) {
    int32_t result = owned_leaf(code);
    return result;
}

__attribute__((noinline)) int32_t owned_recursive(unsigned depth, int32_t code) {
    if (depth) return owned_recursive(depth - 1, code);
    return code;
}

static void *worker(void *argument) {
    int32_t code = *(int32_t *)argument;
    return owned_leaf(code) == code ? NULL : (void *)1;
}

int main(void) {
    // Permit only this harness parent and its debugger descendants to trace
    // this disposable process, including on Yama-restricted development hosts.
    if (prctl(PR_SET_PTRACER, getppid(), 0, 0, 0)) return 2;
    puts("OWNED_TRACE_READY");
    fflush(stdout);
    char gate;
    if (read(STDIN_FILENO, &gate, 1) != 1) return 2;

    const int32_t codes[] = {0, (int32_t)0x803d0013u, (int32_t)0x80004005u, 0};
    for (unsigned i = 0; i < sizeof(codes) / sizeof(codes[0]); i++)
        if (owned_outer(codes[i]) != codes[i]) return 3;
    if (owned_recursive(2, (int32_t)0x80070057u) != (int32_t)0x80070057u) return 3;

    pthread_t threads[2];
    int32_t threadCodes[] = {(int32_t)0x80070005u, (int32_t)0x80072f8fu};
    for (unsigned i = 0; i < 2; i++)
        if (pthread_create(&threads[i], NULL, worker, &threadCodes[i])) return 4;
    for (unsigned i = 0; i < 2; i++) {
        void *result;
        if (pthread_join(threads[i], &result) || result) return 4;
    }

    // Remain alive without consuming CPU until the debugger has detached.
    return read(STDIN_FILENO, &gate, 1) == 1 ? 0 : 2;
}
