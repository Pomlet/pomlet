#include <assert.h>
#include <stdio.h>

#include <PomletUnwindProbe/PomletUnwindProbe.h>

__attribute__((noinline)) static void inner(void) {
    assert(PomletUnwindProbe(0) == 1);
}

__attribute__((noinline)) static void outer(void) {
    inner();
}

int main(void) {
    outer();

    fprintf(stderr, "ORDINARY UNWIND PASS\n");
    return 0;
}
