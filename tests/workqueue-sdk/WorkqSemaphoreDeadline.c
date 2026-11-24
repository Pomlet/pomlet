#include <darling/emulation/common/workq_semaphore.h>
#include <assert.h>
#include <errno.h>
#include <pthread.h>
#include <signal.h>
#include <stdio.h>
#include <sys/syscall.h>
#include <unistd.h>

static pthread_t waiter;
static volatile sig_atomic_t interruptions;

int __linux_futex_reterr(int *sem, int operation, int expected,
        const struct timespec *timeout, int *other, int value)
{
    int result = syscall(SYS_futex, sem, operation, expected, timeout, other, value);
    return result < 0 ? -errno : result;
}

static void interruptWait(int unused)
{
    (void)unused;
    interruptions++;
}

static void *sendInterruptions(void *unused)
{
    (void)unused;
    const struct timespec interval = {0, 20000000};
    for (unsigned i = 0; i < 100; ++i) {
        nanosleep(&interval, NULL);
        assert(pthread_kill(waiter, SIGUSR1) == 0);
    }
    return NULL;
}

static double monotonicTime(void)
{
    struct timespec now;
    assert(clock_gettime(CLOCK_MONOTONIC, &now) == 0);
    return now.tv_sec + now.tv_nsec / 1e9;
}

int main(void)
{
    alarm(6);
    struct sigaction action = {0}, previous;
    action.sa_handler = interruptWait;
    sigemptyset(&action.sa_mask);
    assert(sigaction(SIGUSR1, &action, &previous) == 0);
    waiter = pthread_self();
    pthread_t sender;
    assert(pthread_create(&sender, NULL, sendInterruptions, NULL) == 0);

    int semaphore = 0;
    double start = monotonicTime();
    int acquired = workq_semaphore_down(&semaphore, 1);
    double elapsed = monotonicTime() - start;
    assert(pthread_join(sender, NULL) == 0);
    assert(sigaction(SIGUSR1, &previous, NULL) == 0);
    fprintf(stderr, "WORKQ DEADLINE acquired=%d elapsed=%.6f signals=%d\n",
            acquired, elapsed, (int)interruptions);
    assert(!acquired && semaphore == 0 && interruptions >= 10);
    assert(elapsed >= 0.9 && elapsed < 1.75);
    puts("WORKQ SEMAPHORE INTERRUPTED DEADLINE PASS");
}
