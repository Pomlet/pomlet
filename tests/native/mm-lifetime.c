#define _GNU_SOURCE
#define _FILE_OFFSET_BITS 64
#include <assert.h>
#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sched.h>
#include <sys/resource.h>
#include <sys/wait.h>
#include <unistd.h>

static void sendStage(int fd, char stage) {
    assert(write(fd, &stage, 1) == 1);
}

static void receiveStage(int fd, char expected) {
    char stage;
    assert(read(fd, &stage, 1) == 1 && stage == expected);
}

static int openMemory(pid_t pid) {
    char path[64];
    snprintf(path, sizeof(path), "/proc/%d/mem", pid);
    int fd = open(path, O_RDONLY | O_CLOEXEC);
    assert(fd >= 0);
    return fd;
}

static int retired(int fd) {
    char unused;
    errno = 0;
    // Outside Linux user address space. No process data can be returned here.
    ssize_t result = pread(fd, &unused, 1, INT64_MAX);
    assert(result == 0 || (result == -1 && errno == EIO));
    return result == 0;
}

struct childContext {
    int *stages;
    int *commands;
    const char *executable;
};

static int runChild(void *argument) {
    struct childContext *context = argument;
    int *stages = context->stages, *commands = context->commands;
    alarm(20);
    close(stages[0]);
    close(commands[1]);
    sendStage(stages[1], 'a');
    receiveStage(commands[0], 'g');

    // Closing an arbitrary pipe must not look like a real exec.
    int fake[2];
    assert(pipe(fake) == 0);
    close(fake[0]);
    close(fake[1]);
    execl("/pomlet-owned-mm-test-missing/executable", "missing", (char *)NULL);
    assert(errno == ENOENT);
    sendStage(stages[1], 'b');
    receiveStage(commands[0], 'g');

    char output[16], input[16];
    snprintf(output, sizeof(output), "%d", stages[1]);
    snprintf(input, sizeof(input), "%d", commands[0]);
    execl(context->executable, context->executable, "--after-exec", output, input, (char *)NULL);
    _exit(2);
}

int main(int argc, char **argv) {
    struct rlimit core = {0, 0};
    assert(setrlimit(RLIMIT_CORE, &core) == 0);
    alarm(20);
    if (argc == 4 && !strcmp(argv[1], "--after-exec")) {
        int output = atoi(argv[2]), input = atoi(argv[3]);
        sendStage(output, 'c');
        receiveStage(input, 'g');
        return 0;
    }
    int shared = argc == 2 && !strcmp(argv[1], "--shared-mm");
    assert(argc == 1 || shared);

    int stages[2], commands[2];
    assert(pipe(stages) == 0 && pipe(commands) == 0);
    struct childContext context = {stages, commands, argv[0]};
    void *stack = shared ? malloc(1024 * 1024) : NULL;
    assert(!shared || stack);
    pid_t child = shared ? clone(runChild, (char *)stack + 1024 * 1024, CLONE_VM | SIGCHLD, &context) : fork();
    assert(child >= 0);
    if (!child) {
        return runChild(&context);
    }
    close(stages[1]);
    close(commands[0]);
    receiveStage(stages[0], 'a');
    int original = openMemory(child);
    assert(!retired(original));
    sendStage(commands[1], 'g');
    receiveStage(stages[0], 'b');
    assert(!retired(original));
    sendStage(commands[1], 'g');
    receiveStage(stages[0], 'c');
    int execRetired = retired(original);
    assert(execRetired == !shared);
    int current = openMemory(child);
    assert(!retired(current));
    sendStage(commands[1], 'g');

    int status;
    assert(waitpid(child, &status, 0) == child && WIFEXITED(status) && WEXITSTATUS(status) == 0);
    assert(retired(current));
    close(original);
    close(current);
    close(stages[0]);
    close(commands[1]);
    free(stack);
    printf("MM LIFETIME live=1 fakeSignalPreserved=1 failedExecPreserved=1 successfulExecRetired=%d sharedMmAlive=%d freshLive=1 exitRetired=1\n",
        execRetired, shared);
    return 0;
}
