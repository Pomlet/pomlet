#include <mach/mach.h>
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/resource.h>
#include <sys/wait.h>
#include <unistd.h>

static int readToken(audit_token_t *token) {
    mach_msg_type_number_t count = TASK_AUDIT_TOKEN_COUNT;
    return task_info(mach_task_self(), TASK_AUDIT_TOKEN, (task_info_t)token, &count) == KERN_SUCCESS
        && count == TASK_AUDIT_TOKEN_COUNT && token->val[5] == (unsigned)getpid();
}

static int sameCredentials(const audit_token_t *left, const audit_token_t *right) {
    return !memcmp(left->val, right->val, 5 * sizeof(left->val[0])) && left->val[6] == right->val[6];
}

int main(int argc, char **argv) {
    struct rlimit core = {0, 0};
    if (setrlimit(RLIMIT_CORE, &core) || !getenv("POMLET_OWNED_CACHE_PREFIX")
        || access("/private/var/db/pomlet-owned-cache-marker", F_OK)) return 2;
    alarm(30);

    audit_token_t parent;
    if (!readToken(&parent)) return 2;
    if (argc == 3 && !strcmp(argv[1], "--after-exec")) {
        char *end;
        long descriptor = strtol(argv[2], &end, 10);
        if (*end || descriptor < 3 || descriptor > 1024) return 2;
        return write((int)descriptor, &parent, sizeof(parent)) == sizeof(parent) ? 0 : 2;
    }
    if (argc != 1) return 2;

    int channel[2];
    if (pipe(channel)) return 2;
    pid_t child = fork();
    if (child < 0) return 2;
    if (!child) {
        close(channel[0]);
        audit_token_t forked;
        if (!readToken(&forked) || write(channel[1], &forked, sizeof(forked)) != sizeof(forked)) _exit(2);

        execl("/private/var/pomlet-audit-token-missing/executable", "missing", (char *)NULL);
        if (errno != ENOENT || !readToken(&forked)
            || write(channel[1], &forked, sizeof(forked)) != sizeof(forked)) _exit(2);

        char descriptor[16];
        snprintf(descriptor, sizeof(descriptor), "%d", channel[1]);
        execl(argv[0], argv[0], "--after-exec", descriptor, (char *)NULL);
        _exit(2);
    }
    close(channel[1]);

    audit_token_t tokens[3];
    size_t received = 0;
    while (received < sizeof(tokens)) {
        ssize_t size = read(channel[0], (char *)tokens + received, sizeof(tokens) - received);
        if (size <= 0) break;
        received += (size_t)size;
    }
    close(channel[0]);
    int status;
    if (waitpid(child, &status, 0) != child || !WIFEXITED(status) || WEXITSTATUS(status)
        || received != sizeof(tokens)) return 2;

    int nonzero = parent.val[7] && tokens[0].val[7] && tokens[2].val[7];
    int forkVersion = parent.val[7] != tokens[0].val[7];
    int failedExec = !memcmp(&tokens[0], &tokens[1], sizeof(tokens[0]));
    int execVersion = tokens[0].val[7] != tokens[2].val[7] && parent.val[7] != tokens[2].val[7];
    int samePid = tokens[0].val[5] == (unsigned)child && tokens[2].val[5] == (unsigned)child;
    int credentials = sameCredentials(&parent, &tokens[0]) && sameCredentials(&tokens[0], &tokens[2]);
    int passed = nonzero && forkVersion && failedExec && execVersion && samePid && credentials;
    printf("AUDIT TOKEN LIFECYCLE nonzero=%d forkVersion=%d failedExec=%d execVersion=%d samePid=%d credentials=%d passed=%d\n",
        nonzero, forkVersion, failedExec, execVersion, samePid, credentials, passed);
    return passed ? 0 : 1;
}
