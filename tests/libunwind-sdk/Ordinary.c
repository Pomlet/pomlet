#include <assert.h>
#include <stdio.h>

#include <OrielUnwindProbe/OrielUnwindProbe.h>

__attribute__((noinline)) static void inner(void) {
    assert(OrielUnwindProbe(0) == 1);
}

__attribute__((noinline)) static void outer(void) {
    inner();
}

int main(void) {
    outer();

    fprintf(stderr, "ORDINARY UNWIND PASS\n");
    return 0;
}
