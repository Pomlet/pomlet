#include <dlfcn.h>
#include <errno.h>
#include <pthread.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <sys/sysctl.h>

typedef struct {
    uint32_t platform;
    uint32_t version;
} BuildVersion;

typedef bool (*VersionCheck)(uint32_t, BuildVersion *);

typedef struct {
    VersionCheck check;
    uint32_t version;
    bool passed;
} Worker;

static void *checkOnSmallStack(void *argument) {
    Worker *worker = argument;
    BuildVersion exact = {1, worker->version};
    BuildVersion future = {1, worker->version + 1};
    worker->passed = true;

    for (unsigned i = 0; i < 1024; ++i) {
        if (!worker->check(1, &exact) || worker->check(1, &future)) {
            worker->passed = false;
            break;
        }
    }
    return NULL;
}

int main(void) {
    char text[48] = {0};
    size_t length = sizeof(text);
    unsigned major = 0, minor = 0, patch = 0;
    if (sysctlbyname("kern.osproductversion", text, &length, NULL, 0) ||
        sscanf(text, "%u.%u.%u", &major, &minor, &patch) < 1) {
        fprintf(stderr, "Availability version: system version unavailable errno=%d\n", errno);
        return 2;
    }

    VersionCheck check = (VersionCheck)dlsym(RTLD_DEFAULT, "_availability_version_check");
    if (!check) {
        fputs("Availability version: API missing\n", stderr);
        return 2;
    }
    uint32_t version = (major << 16) | (minor << 8) | patch;
    pthread_attr_t attributes;
    pthread_t thread;
    Worker worker = {check, version, false};
    if (pthread_attr_init(&attributes)) return 2;
    int error = pthread_attr_setstacksize(&attributes, PTHREAD_STACK_MIN);
    if (!error) error = pthread_create(&thread, &attributes, checkOnSmallStack, &worker);
    pthread_attr_destroy(&attributes);
    if (error || pthread_join(thread, NULL)) return 2;

    BuildVersion exact = {1, version};
    BuildVersion prior = {1, version - 1};
    BuildVersion future = {1, version + 1};
    BuildVersion alternatives[] = {{2, UINT32_MAX}, exact};
    bool boundary = check(1, &exact) && check(1, &prior) && !check(1, &future);
    bool alternative = check(2, alternatives);

    printf("Availability version: boundary=%d alternative=%d smallStack=%d\n",
           boundary, alternative, worker.passed);
    return boundary && alternative && worker.passed ? 0 : 2;
}
