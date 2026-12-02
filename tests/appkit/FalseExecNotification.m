#include <mach/mach.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/resource.h>
#include <unistd.h>
#include "../../src/startup/mldr/elfcalls/elfcalls.h"

static int token(audit_token_t *value) {
    mach_msg_type_number_t count = TASK_AUDIT_TOKEN_COUNT;
    return task_info(mach_task_self(), TASK_AUDIT_TOKEN, (task_info_t)value, &count) == KERN_SUCCESS
        && count == TASK_AUDIT_TOKEN_COUNT;
}

int main(int argc, char **argv, char **environment, char **apple) {
    struct rlimit core = {0, 0};
    if (setrlimit(RLIMIT_CORE, &core) || !getenv("POMLET_OWNED_CACHE_PREFIX")
        || access("/private/var/db/pomlet-owned-cache-marker", F_OK)) return 2;
    alarm(20);
    if (argc == 3 && !strcmp(argv[1], "--after-exec")) {
        char *end;
        unsigned long previous = strtoul(argv[2], &end, 10);
        audit_token_t current;
        int passed = !*end && previous && previous <= UINT32_MAX && token(&current)
            && current.val[7] && current.val[7] != previous;
        printf("FALSE EXEC RECOVERY genuineExec=%d\n", passed);
        return passed ? 0 : 1;
    }
    if (argc != 1) return 2;
    const char *helper = getenv("POMLET_OWNED_MM_HELPER");
    if (!helper || strncmp(helper, "/tmp/pomlet-owned-cache-", 23)) return 2;

    struct elf_calls *calls = NULL;
    // Only the loader's public code-pointer entry, never environment values.
    for (unsigned i = 0; apple && apple[i] && i < 4; ++i) {
        if (!strncmp(apple[i], "elf_calls=", 10)) {
            char *end;
            uintptr_t address = strtoull(apple[i] + 10, &end, 16);
            if (*end) return 2;
            calls = (struct elf_calls *)address;
        }
    }
    if (!calls) return 2;
    void *library = calls->dlopen(helper);
    int (*falseExec)(struct elf_calls *) = library ? calls->dlsym(library, "pomlet_false_exec") : NULL;
    if (!falseExec) return 2;

    audit_token_t before, after;
    if (!token(&before)) return 2;
    int result = falseExec(calls);
    int preserved = token(&after) && !memcmp(&before, &after, sizeof(before));
    int rejected = result == -11; // Linux EAGAIN from the native RPC transport.
    printf("FALSE EXEC NOTIFICATION rejected=%d identityPreserved=%d status=%d\n", rejected, preserved, result);
    calls->dlclose(library);
    if (!rejected || !preserved) return 1;

    char previous[16];
    snprintf(previous, sizeof(previous), "%u", before.val[7]);
    fflush(stdout);
    execl(argv[0], argv[0], "--after-exec", previous, (char *)NULL);
    return 2;
}
