#include <libunwind.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <assert.h>

#include <PomletUnwindProbe/PomletUnwindProbe.h>

__attribute__((noinline)) int PomletUnwindProbe(int expectAsyncTag)
{
    uintptr_t top = (uintptr_t)pthread_get_stackaddr_np(pthread_self());
    uintptr_t bottom = top - pthread_get_stacksize_np(pthread_self());
    uintptr_t fp = (uintptr_t)__builtin_frame_address(0);
    unsigned tags = 0;

    for (unsigned depth = 0; depth < 64; depth++) {
        uintptr_t address = fp & ~(UINT64_C(1) << 60);
        if (address < bottom || address > top - 16 || (address & 7))
            break;
        uintptr_t next = *(uintptr_t *)address;
        if (next & (UINT64_C(1) << 60))
            tags++;
        if ((next & ~(UINT64_C(1) << 60)) <= address)
            break;
        fp = next;
    }

    fprintf(stderr, "UNWIND ENTER async=%d observedCompilerTags=%u\n", expectAsyncTag, tags);
    if (expectAsyncTag)
        assert(tags != 0);

    unw_context_t context;
    unw_cursor_t cursor;
    assert(unw_getcontext(&context) == 0);
    assert(unw_init_local(&cursor, &context) == 0);

    unsigned frames = 0;
    int result = 1;
    unsigned publicTags = 0;
    int continuedAfterTag = 0;

    while (frames < 64 && (result = unw_step(&cursor)) > 0) {
        unw_word_t ip = 0, bp = 0;
        assert(unw_get_reg(&cursor, UNW_REG_IP, &ip) == 0);
        assert(unw_get_reg(&cursor, UNW_X86_64_RBP, &bp) == 0);
        fprintf(stderr, "UNWIND frame=%u ip=%llx bp=%llx\n", frames,
                (unsigned long long)ip, (unsigned long long)bp);
        assert(ip != 0);

        if (publicTags != 0)
            continuedAfterTag = 1;
        if (bp & (UINT64_C(1) << 60))
            publicTags++;
        frames++;
    }

    fprintf(stderr, "UNWIND DONE async=%d frames=%u status=%d\n", expectAsyncTag, frames, result);
    assert(result == 0 && frames >= 2);
    if (tags != 0)
        assert(publicTags != 0 && continuedAfterTag);

    return 1;
}
