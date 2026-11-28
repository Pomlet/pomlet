// The shared compatibility stub and the trace path of its function entries.
#include <stdio.h>
#include <stdlib.h>
#include "CompatibilityStub.h"

void AppIntentsCompatibilityStub(void) {}

#ifdef __x86_64__
__attribute__((visibility("hidden"))) void AppIntentsCompatibilityStubCalled(const char *symbol)
{
    static int verbose = -1;
    if (verbose < 0)
        verbose = getenv("STUB_VERBOSE") != NULL;

    if (verbose)
        fprintf(stderr, "STUB: %s called\n", symbol + 1);
}

// Entries jump here with their name in r11, which no calling convention passes arguments in. Every argument and
// return register is restored, so the caller sees what the shared stub would have left.
__asm__(
    ".text\n"
    ".private_extern _AppIntentsCompatibilityStubTrace\n"
    ".p2align 4\n"
    "_AppIntentsCompatibilityStubTrace:\n"
    "pushq %rbp\n"
    "movq %rsp, %rbp\n"
    "pushq %rax\n"
    "pushq %rdi\n"
    "pushq %rsi\n"
    "pushq %rdx\n"
    "pushq %rcx\n"
    "pushq %r8\n"
    "pushq %r9\n"
    "pushq %r10\n"
    "subq $128, %rsp\n"
    "movdqu %xmm0, 0(%rsp)\n"
    "movdqu %xmm1, 16(%rsp)\n"
    "movdqu %xmm2, 32(%rsp)\n"
    "movdqu %xmm3, 48(%rsp)\n"
    "movdqu %xmm4, 64(%rsp)\n"
    "movdqu %xmm5, 80(%rsp)\n"
    "movdqu %xmm6, 96(%rsp)\n"
    "movdqu %xmm7, 112(%rsp)\n"
    "movq %r11, %rdi\n"
    "callq _AppIntentsCompatibilityStubCalled\n"
    "movdqu 0(%rsp), %xmm0\n"
    "movdqu 16(%rsp), %xmm1\n"
    "movdqu 32(%rsp), %xmm2\n"
    "movdqu 48(%rsp), %xmm3\n"
    "movdqu 64(%rsp), %xmm4\n"
    "movdqu 80(%rsp), %xmm5\n"
    "movdqu 96(%rsp), %xmm6\n"
    "movdqu 112(%rsp), %xmm7\n"
    "addq $128, %rsp\n"
    "popq %r10\n"
    "popq %r9\n"
    "popq %r8\n"
    "popq %rcx\n"
    "popq %rdx\n"
    "popq %rsi\n"
    "popq %rdi\n"
    "popq %rax\n"
    "popq %rbp\n"
    "retq\n");
#endif
