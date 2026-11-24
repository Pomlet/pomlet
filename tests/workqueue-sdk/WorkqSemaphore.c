#include <assert.h>
#include <errno.h>
#include <stdio.h>
#include <time.h>

#include <darling/emulation/common/workq_semaphore.h>

static int postPending;

enum WaitMode { PostAtWait, InterruptThenPost, SpuriousThenPost, Timeout };
static enum WaitMode mode;
static unsigned waits;

int __linux_futex_reterr(int *sem, int operation, int expected,
        const struct timespec *timeout, int *other, int value) {
    if (operation == FUTEX_WAKE) return 0;
    assert(operation == FUTEX_WAIT);
    (void)expected;
    (void)timeout;
    (void)other;
    (void)value;
    waits++;
    if (mode == Timeout) return -ETIMEDOUT;
    if (mode == InterruptThenPost && waits == 1) return -EINTR;
    if (mode == SpuriousThenPost && waits == 1) return 0;
    if (postPending) {
        postPending = 0;
        workq_semaphore_up(sem);
    } else if (__atomic_load_n(sem, __ATOMIC_SEQ_CST) <= 0 && mode != PostAtWait) {
        workq_semaphore_up(sem);
    }
    return -EAGAIN;
}

int __linux_futex(int *sem, int operation, int expected,
        const struct timespec *timeout, int *other, int value) {
    int result = __linux_futex_reterr(sem, operation, expected, timeout, other, value);
    if (result >= 0) return result;
    errno = -result;
    return -1;
}

static void postedDuringWait(enum WaitMode selected) {
    int sem = 0;
    mode = selected;
    waits = 0;
    postPending = 1;
    int acquired = workq_semaphore_down(&sem, 1);
    fprintf(stderr, "WORKQ SEM mode=%d acquired=%d remaining=%d waits=%u\n",
            mode, acquired, sem, waits);
    assert(acquired == 1 && sem == 0);
}

int main(void) {
    postedDuringWait(PostAtWait);
    postedDuringWait(InterruptThenPost);
    postedDuringWait(SpuriousThenPost);
    int sem = 0;
    workq_semaphore_up(&sem);
    workq_semaphore_up(&sem);
    assert(workq_semaphore_down(&sem, 0) == 1);
    assert(workq_semaphore_down(&sem, 0) == 1);
    mode = Timeout;
    assert(workq_semaphore_down(&sem, 0) == 0);
    assert(sem == 0);
    puts("WORKQ SEMAPHORE POST RACE INTERRUPT SPURIOUS COUNT TIMEOUT PASS");
}
