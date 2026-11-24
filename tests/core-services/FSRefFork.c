/* SDK regression: fork while genuine FSRef lookups run in other threads. */
#include <CoreServices/CoreServices.h>
#include <assert.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <pthread.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/resource.h>
#include <sys/syscall.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>

static FSRef original;
static char filename[PATH_MAX];
static pthread_mutex_t readyMutex = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t readyCondition = PTHREAD_COND_INITIALIZER;
static unsigned ready;
static int stop;

static void *lookupWorker(void *unused) {
    (void)unused;
    UInt8 path[PATH_MAX];
    assert(FSRefMakePath(&original, path, sizeof(path)) == noErr);
    assert(pthread_mutex_lock(&readyMutex) == 0);
    ++ready;
    assert(pthread_cond_signal(&readyCondition) == 0);
    assert(pthread_mutex_unlock(&readyMutex) == 0);

    while (!__atomic_load_n(&stop, __ATOMIC_ACQUIRE)) {
        FSRef repeated;
        assert(FSPathMakeRef((const UInt8 *)filename, &repeated, NULL) == noErr);
        assert(FSRefMakePath(&original, path, sizeof(path)) == noErr);
        assert(strcmp((const char *)path, filename) == 0);
    }
    return NULL;
}

static void waitChild(pid_t child) {
    int status;
    for (unsigned retry = 0; retry < 300; ++retry) {
        pid_t result = waitpid(child, &status, WNOHANG);
        assert(result == 0 || result == child);
        if (result == child) {
            assert(WIFEXITED(status) && WEXITSTATUS(status) == 0);
            return;
        }
        usleep(10000);
    }
    assert(kill(child, SIGKILL) == 0);
    assert(waitpid(child, &status, 0) == child);
    fputs("FSREF FORK FAIL child registry did not make progress\n", stderr);
    assert(0);
}

int main(int argc, char **argv) {
    assert(argc == 2);
    fputs("FSREF FORK ENTER main\n", stderr);
    char root[PATH_MAX];
    assert(snprintf(root, sizeof(root), "%s/fsref-fork.XXXXXX", argv[1]) < sizeof(root));
    assert(mkdtemp(root));
    assert(snprintf(filename, sizeof(filename), "%s/document", root) < sizeof(filename));
    int fd = open(filename, O_CREAT | O_EXCL | O_WRONLY, 0600);
    assert(fd >= 0 && close(fd) == 0);
    assert(FSPathMakeRef((const UInt8 *)filename, &original, NULL) == noErr);

    fputs("FSREF FORK ENTER workers\n", stderr);
    pthread_t workers[4];
    for (unsigned i = 0; i < 4; ++i)
        assert(pthread_create(&workers[i], NULL, lookupWorker, NULL) == 0);
    assert(pthread_mutex_lock(&readyMutex) == 0);
    while (ready != 4)
        assert(pthread_cond_wait(&readyCondition, &readyMutex) == 0);
    assert(pthread_mutex_unlock(&readyMutex) == 0);

    fputs("FSREF FORK ENTER concurrent fork\n", stderr);
    for (unsigned iteration = 0; iteration < 12; ++iteration) {
        pid_t child = fork();
        assert(child >= 0);
        if (child == 0) {
            UInt8 path[PATH_MAX];
            FSRef fresh;
            /* Process-local parent references are explicitly invalid in the child. */
            if (FSRefMakePath(&original, path, sizeof(path)) != fnfErr)
                _exit(101);
            struct stat identity, candidate;
            if (stat(filename, &identity) != 0)
                _exit(106);
            /* Private registry descriptors, including in-flight allocations,
             * must be closed before the child starts its own registry. */
            for (int fd = 0; fd < 512; ++fd) {
                if (fstat(fd, &candidate) == 0 && candidate.st_dev == identity.st_dev &&
                    candidate.st_ino == identity.st_ino)
                    _exit(107);
            }
            if (FSPathMakeRef((const UInt8 *)filename, &fresh, NULL) != noErr)
                _exit(102);
            if (FSRefMakePath(&fresh, path, sizeof(path)) != noErr)
                _exit(103);
            if (strcmp((const char *)path, filename) != 0)
                _exit(104);
            _exit(0);
        }
        waitChild(child);
    }

    fputs("FSREF FORK ENTER worker shutdown\n", stderr);
    __atomic_store_n(&stop, 1, __ATOMIC_RELEASE);
    for (unsigned i = 0; i < 4; ++i)
        assert(pthread_join(workers[i], NULL) == 0);

    /* A real failing Linux fork must release the parent's registry lock. */
    fputs("FSREF FORK ENTER fork error control\n", stderr);
    struct rlimit saved, limited;
    assert(getrlimit(RLIMIT_NPROC, &saved) == 0);
    limited = saved;
    limited.rlim_cur = 0;
    assert(setrlimit(RLIMIT_NPROC, &limited) == 0);
    fputs("FSREF FORK ENTER resource limited fork\n", stderr);
    errno = 0;
    /* Dispatch the real kernel fork without client atfork handlers that may need
     * resources themselves. Public fork was exercised concurrently above. */
    pid_t failed = (pid_t)syscall(SYS_fork);
    if (failed == 0)
        _exit(105);
    fputs("FSREF FORK ENTER failed fork returned\n", stderr);
    int failure = errno;
    assert(setrlimit(RLIMIT_NPROC, &saved) == 0);
    assert(failed == -1 && failure == EAGAIN);

    UInt8 path[PATH_MAX];
    assert(FSRefMakePath(&original, path, sizeof(path)) == noErr);
    assert(strcmp((const char *)path, filename) == 0);
    assert(unlink(filename) == 0 && rmdir(root) == 0);
    puts("FSREF FORK PASS concurrent-workers=4 forks=12 child-reset parent-identity fork-error-unlock");
    return 0;
}
