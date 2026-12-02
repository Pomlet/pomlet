#include <errno.h>
#include <mach/mach.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/resource.h>
#include <sys/wait.h>
#include <unistd.h>

extern int csops_audittoken(pid_t, unsigned int, void *, size_t, audit_token_t *);

static int query(pid_t pid, audit_token_t *token, int expected) {
    unsigned int flags = 0;
    errno = 0;
    int status = csops_audittoken(pid, 0 /* CS_OPS_STATUS */, &flags, sizeof(flags), token);
    return expected ? status == -1 && errno == expected : status == 0;
}

static int queryChild(void) {
    int channel[2], release[2];
    if (pipe(channel)) return 0;
    if (pipe(release)) {
        close(channel[0]);
        close(channel[1]);
        return 0;
    }

    pid_t child = fork();
    if (!child) {
        close(channel[0]);
        close(release[1]);
        audit_token_t token;
        mach_msg_type_number_t count = TASK_AUDIT_TOKEN_COUNT;
        if (task_info(mach_task_self(), TASK_AUDIT_TOKEN, (task_info_t)&token, &count) != KERN_SUCCESS
            || count != TASK_AUDIT_TOKEN_COUNT || write(channel[1], &token, sizeof(token)) != sizeof(token)) _exit(2);
        char done;
        _exit(read(release[0], &done, 1) == 1 ? 0 : 2);
    }
    close(channel[1]);
    close(release[0]);

    audit_token_t token;
    int passed = child > 0 && read(channel[0], &token, sizeof(token)) == sizeof(token)
        && token.val[5] == (unsigned)child && query(child, &token, 0);
    if (passed) {
        token.val[7] ^= 1;
        passed = query(child, &token, ESRCH);
    }
    close(channel[0]);
    if (child > 0) passed &= write(release[1], "x", 1) == 1;
    close(release[1]);
    int status;
    return child > 0 && waitpid(child, &status, 0) == child
        && WIFEXITED(status) && WEXITSTATUS(status) == 0 && passed;
}

int main(int argc, char **argv) {
    struct rlimit core = {0, 0};
    if (setrlimit(RLIMIT_CORE, &core) || !getenv("POMLET_OWNED_CACHE_PREFIX")
        || access("/private/var/db/pomlet-owned-cache-marker", F_OK)) return 2;
    alarm(30);

    audit_token_t token;
    mach_msg_type_number_t count = TASK_AUDIT_TOKEN_COUNT;
    if (task_info(mach_task_self(), TASK_AUDIT_TOKEN, (task_info_t)&token, &count) != KERN_SUCCESS
        || count != TASK_AUDIT_TOKEN_COUNT) return 2;

    if (argc == 3 && !strcmp(argv[1], "--previous-version")) {
        char *end;
        unsigned long previous = strtoul(argv[2], &end, 10);
        if (*end || !previous || previous > UINT32_MAX) return 2;
        audit_token_t beforeExec = token;
        beforeExec.val[7] = (unsigned int)previous;
        int passed = token.val[7] != beforeExec.val[7]
            && query(getpid(), &token, 0) && query(getpid(), &beforeExec, ESRCH);
        printf("CODE SIGNING AUDIT EXEC staleRejected=%d\n", passed);
        return passed ? 0 : 1;
    }
    if (argc != 1) return 2;

    int current = query(getpid(), &token, 0) && query(0, &token, 0);
    audit_token_t wrongPid = token;
    wrongPid.val[5] ^= 1;
    int pidRejected = query(getpid(), &wrongPid, ESRCH);
    audit_token_t stale = token;
    stale.val[7] ^= 1;
    int versionRejected = query(getpid(), &stale, ESRCH);
    int nullRejected = query(getpid(), NULL, EINVAL);
    audit_token_t absent = token;
    absent.val[5] = 0x7fffffff;
    int absentRejected = query((pid_t)absent.val[5], &absent, ESRCH);
    int child = queryChild();
    int passed = current && pidRejected && versionRejected && nullRejected && absentRejected && child;
    printf("CODE SIGNING AUDIT TOKEN current=%d pidRejected=%d versionRejected=%d nullRejected=%d absentRejected=%d child=%d passed=%d\n",
        current, pidRejected, versionRejected, nullRejected, absentRejected, child, passed);
    if (!passed) return 1;

    char previous[16];
    snprintf(previous, sizeof(previous), "%u", token.val[7]);
    fflush(stdout);
    execl(argv[0], argv[0], "--previous-version", previous, (char *)NULL);
    return 2;
}
