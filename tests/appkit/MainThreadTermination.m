#include <crt_externs.h>
#include <errno.h>
#include <pthread.h>
#include <signal.h>
#include <spawn.h>
#include <stdbool.h>
#include <stdio.h>
#include <string.h>
#include <sys/select.h>
#include <sys/wait.h>
#include <unistd.h>

static pthread_t initialThread;

static void *worker(void *unused)
{
    void *value = NULL;
    if (pthread_join(initialThread, &value) != 0 || value != (void *)17)
        _exit(20);

    if (write(STDOUT_FILENO, "R", 1) != 1)
        _exit(21);
    for (;;)
        pause();
}

int main(int argc, char **argv)
{
    if (argc == 2 && strcmp(argv[1], "--child") == 0) {
        initialThread = pthread_self();
        pthread_t thread;
        if (pthread_create(&thread, NULL, worker, NULL) != 0)
            return 22;
        pthread_exit((void *)17);
    }

    int descriptors[2];
    if (pipe(descriptors) != 0)
        return 1;

    posix_spawn_file_actions_t actions;
    posix_spawn_file_actions_init(&actions);
    posix_spawn_file_actions_adddup2(&actions, descriptors[1], STDOUT_FILENO);
    posix_spawn_file_actions_addclose(&actions, descriptors[0]);
    posix_spawn_file_actions_addclose(&actions, descriptors[1]);
    char *arguments[] = {argv[0], "--child", NULL};
    pid_t child;
    int spawned = posix_spawn(&child, argv[0], &actions, NULL, arguments, *_NSGetEnviron());
    posix_spawn_file_actions_destroy(&actions);
    close(descriptors[1]);
    if (spawned != 0) {
        close(descriptors[0]);
        return 2;
    }

    fd_set ready;
    FD_ZERO(&ready);
    FD_SET(descriptors[0], &ready);
    struct timeval timeout = {.tv_sec = 5};
    char byte = 0;
    int selected = select(descriptors[0] + 1, &ready, NULL, NULL, &timeout);
    bool joined = selected == 1 && read(descriptors[0], &byte, 1) == 1 && byte == 'R';
    close(descriptors[0]);

    // pthread_join observes completion before the runtime finishes retiring its
    // native thread. Let that final cleanup finish before exercising delivery.
    usleep(100000);
    int sent = joined ? kill(child, SIGTERM) : -1;
    int status = 0;
    pid_t waited = 0;
    for (unsigned i = 0; i < 300 && waited == 0; ++i) {
        waited = waitpid(child, &status, WNOHANG);
        if (waited < 0 && errno == EINTR)
            waited = 0;
        if (waited == 0)
            usleep(10000);
    }
    if (waited == 0) {
        kill(child, SIGKILL);
        while (waitpid(child, &status, 0) < 0 && errno == EINTR) {}
    }

    bool success = joined && sent == 0 && waited == child &&
                   WIFSIGNALED(status) && WTERMSIG(status) == SIGTERM;
    printf("MAIN THREAD TERMINATION joined=%d sent=%d exited=%d signal=%d pass=%d\n",
           joined, sent == 0, waited == child,
           WIFSIGNALED(status) ? WTERMSIG(status) : 0, success);
    return success ? 0 : 3;
}
