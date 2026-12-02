#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/resource.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>

static void stage(const char *name) {
    char path[160];
    snprintf(path, sizeof(path), "/private/var/db/pomlet-image-lifetime/%s-ready", name);
    int fd = open(path, O_WRONLY | O_CREAT | O_EXCL, 0600);
    if (fd < 0 || close(fd)) _exit(2);
    snprintf(path, sizeof(path), "/private/var/db/pomlet-image-lifetime/%s-go", name);
    while (access(path, F_OK)) usleep(20000);
}

int main(int argc, char **argv) {
    struct rlimit core = {0, 0};
    if (setrlimit(RLIMIT_CORE, &core) || !getenv("POMLET_OWNED_CACHE_PREFIX")
        || access("/private/var/db/pomlet-owned-cache-marker", F_OK)) return 2;
    alarm(60);

    pid_t child;
    if (argc == 1) {
        if (mkdir("/private/var/db/pomlet-image-lifetime", 0700)) return 2;
        stage("loaded");
        child = fork();
        if (child < 0) return 2;
        if (!child) {
            stage("child");
            _exit(0);
        }
        while (access("/private/var/db/pomlet-image-lifetime/child-ready", F_OK)) usleep(20000);
        stage("forked");
        char pid[16];
        snprintf(pid, sizeof(pid), "%d", child);
        execl(argv[0], argv[0], "--after-exec", pid, (char *)NULL);
        return 2;
    }
    if (argc != 3 || strcmp(argv[1], "--after-exec")) return 2;
    char *end;
    long parsed = strtol(argv[2], &end, 10);
    if (*end || parsed <= 0 || parsed > 0x7fffffff) return 2;
    child = (pid_t)parsed;
    stage("executed");
    int status;
    if (waitpid(child, &status, 0) != child || !WIFEXITED(status) || WEXITSTATUS(status)) return 2;
    stage("child-exited");
    puts("EXECUTABLE IMAGE LIFETIME completed=1");
    return 0;
}
