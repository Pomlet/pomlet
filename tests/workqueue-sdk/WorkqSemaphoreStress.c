#include <darling/emulation/common/workq_semaphore.h>
#include <assert.h>
#include <errno.h>
#include <pthread.h>
#include <sched.h>
#include <stdio.h>
#include <sys/syscall.h>
#include <unistd.h>

static int semaphore;
static int consumed;
static int failures;
enum { consumers = 4, producers = 2, perConsumer = 2000 };

int __linux_futex_reterr(int *sem, int operation, int expected,
        const struct timespec *timeout, int *other, int value) {
    int result = syscall(SYS_futex, sem, operation, expected, timeout, other, value);
    return result < 0 ? -errno : result;
}

static void *consume(void *unused) {
    (void)unused;
    for (unsigned i = 0; i < perConsumer; i++) {
        if (!workq_semaphore_down(&semaphore, 5)) {
            __atomic_fetch_add(&failures, 1, __ATOMIC_RELAXED);
            break;
        }
        __atomic_fetch_add(&consumed, 1, __ATOMIC_RELAXED);
    }
    return NULL;
}

static void *produce(void *unused) {
    (void)unused;
    for (unsigned i = 0; i < consumers * perConsumer / producers; i++) {
        workq_semaphore_up(&semaphore);
        if (i % 31 == 0) sched_yield();
    }
    return NULL;
}

int main(void) {
    pthread_t readers[consumers], writers[producers];
    for (unsigned i = 0; i < consumers; i++)
        assert(pthread_create(&readers[i], NULL, consume, NULL) == 0);
    for (unsigned i = 0; i < producers; i++)
        assert(pthread_create(&writers[i], NULL, produce, NULL) == 0);
    for (unsigned i = 0; i < producers; i++)
        assert(pthread_join(writers[i], NULL) == 0);
    for (unsigned i = 0; i < consumers; i++)
        assert(pthread_join(readers[i], NULL) == 0);
    fprintf(stderr, "WORKQ STRESS consumed=%d remaining=%d failures=%d\n",
            consumed, semaphore, failures);
    assert(failures == 0 && consumed == consumers * perConsumer && semaphore == 0);
}
