/* Genuine libsystem_kernel wrapper control; no client atfork registration. */
#include <assert.h>
#include <errno.h>
#include <stdio.h>
#include <sys/resource.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>

extern pid_t __fork(void);

static void successfulFork(void) {
    pid_t child = __fork();
    assert(child >= 0);
    if (child == 0)
        _exit(0);
    int status;
    assert(waitpid(child, &status, 0) == child);
    assert(WIFEXITED(status) && WEXITSTATUS(status) == 0);
}

int main(void) {
    successfulFork();
    struct rlimit saved, limited;
    assert(getrlimit(RLIMIT_NPROC, &saved) == 0);
    limited = saved;
    limited.rlim_cur = 0;
    assert(setrlimit(RLIMIT_NPROC, &limited) == 0);
    errno = 0;
    pid_t result = __fork();
    if (result == 0)
        _exit(101);
    int error = errno;
    assert(setrlimit(RLIMIT_NPROC, &saved) == 0);
    fprintf(stderr, "FORK WRAPPER result=%ld errno=%d\n", (long)result, error);
    assert(result == -1 && error == EAGAIN);
    successfulFork();
    puts("FORK WRAPPER PASS parent-pid child-zero EAGAIN positive-errno recovery");
    return 0;
}
