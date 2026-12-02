/* Compile against Apple's SDK; run only in a disposable Darling prefix.
 * argv[1] is an existing disposable directory. No user document is used. */
#include <CoreServices/CoreServices.h>
#include <assert.h>
#include <fcntl.h>
#include <limits.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#define WORKERS 8

static pthread_mutex_t startMutex = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t startCondition = PTHREAD_COND_INITIALIZER;
static unsigned waiting;
static int started;

struct Worker {
    FSRef source;
    FSRef result;
    OSStatus status;
};

static void writeFile(const char *path, const char *text) {
    int fd = open(path, O_CREAT | O_EXCL | O_WRONLY, 0600);
    assert(fd >= 0);
    size_t length = strlen(text);
    assert(write(fd, text, length) == (ssize_t)length);
    assert(close(fd) == 0);
}

static void assertFile(const char *path, const char *text) {
    char bytes[128];
    int fd = open(path, O_RDONLY);
    assert(fd >= 0);
    ssize_t length = read(fd, bytes, sizeof(bytes));
    assert(length == (ssize_t)strlen(text));
    assert(memcmp(bytes, text, (size_t)length) == 0);
    assert(close(fd) == 0);
}

static void *moveWorker(void *raw) {
    struct Worker *worker = raw;
    assert(pthread_mutex_lock(&startMutex) == 0);
    ++waiting;
    assert(pthread_cond_broadcast(&startCondition) == 0);
    while (!started)
        assert(pthread_cond_wait(&startCondition, &startMutex) == 0);
    assert(pthread_mutex_unlock(&startMutex) == 0);

    worker->status = FSMoveObjectToTrashSync(&worker->source, &worker->result, 0);
    return NULL;
}

int main(int argc, char **argv) {
    assert(argc == 2);
    /* Explicit runtime guard: this is not a native Trash integration test. */
    assert(getenv("POMLET_DARLING") && strcmp(getenv("POMLET_DARLING"), "1") == 0);
    char home[PATH_MAX];
    assert(snprintf(home, sizeof(home), "%s/trash-no-replace.XXXXXX", argv[1]) < sizeof(home));
    assert(mkdtemp(home) != NULL);
    assert(setenv("HOME", home, 1) == 0);
    char trash[PATH_MAX];
    assert(snprintf(trash, sizeof(trash), "%s/.Trash", home) < sizeof(trash));
    assert(mkdir(trash, 0700) == 0);

    char path[PATH_MAX];
    assert(snprintf(path, sizeof(path), "%s/report.txt", trash) < sizeof(path));
    writeFile(path, "existing base document");
    char pidCollision[PATH_MAX];
    assert(snprintf(pidCollision, sizeof(pidCollision), "%s/report.txt.%ld", trash, (long)getpid()) < sizeof(pidCollision));
    writeFile(pidCollision, "existing PID document");
    char linkCollision[PATH_MAX];
    assert(snprintf(linkCollision, sizeof(linkCollision), "%s/report.txt.%ld.1", trash, (long)getpid()) < sizeof(linkCollision));
    assert(symlink("missing-target", linkCollision) == 0);

    /* Ordinary unique names move successfully with and without a returned FSRef. */
    char ordinarySource[PATH_MAX];
    char ordinaryDestination[PATH_MAX];
    assert(snprintf(ordinarySource, sizeof(ordinarySource), "%s/ordinary.txt", home) < sizeof(ordinarySource));
    assert(snprintf(ordinaryDestination, sizeof(ordinaryDestination), "%s/ordinary.txt", trash) < sizeof(ordinaryDestination));
    writeFile(ordinarySource, "ordinary document");
    FSRef ordinaryRef, ordinaryResult;
    assert(FSPathMakeRef((const UInt8 *)ordinarySource, &ordinaryRef, NULL) == noErr);
    assert(FSMoveObjectToTrashSync(&ordinaryRef, &ordinaryResult, 0) == noErr);
    assert(FSRefMakePath(&ordinaryResult, (UInt8 *)path, sizeof(path)) == noErr);
    assert(strcmp(path, ordinaryDestination) == 0);
    assertFile(path, "ordinary document");
    assert(access(ordinarySource, F_OK) == -1);
    assert(unlink(path) == 0);

    writeFile(ordinarySource, "no result requested");
    assert(FSPathMakeRef((const UInt8 *)ordinarySource, &ordinaryRef, NULL) == noErr);
    assert(FSMoveObjectToTrashSync(&ordinaryRef, NULL, 0) == noErr);
    assertFile(ordinaryDestination, "no result requested");
    assert(unlink(ordinaryDestination) == 0);

    struct Worker workers[WORKERS];
    pthread_t threads[WORKERS];
    for (unsigned index = 0; index < WORKERS; ++index) {
        char directory[PATH_MAX];
        assert(snprintf(directory, sizeof(directory), "%s/incoming-%u", home, index) < sizeof(directory));
        assert(mkdir(directory, 0700) == 0);
        assert(snprintf(path, sizeof(path), "%s/report.txt", directory) < sizeof(path));
        char content[64];
        snprintf(content, sizeof(content), "incoming document %u", index);
        writeFile(path, content);
        assert(FSPathMakeRef((const UInt8 *)path, &workers[index].source, NULL) == noErr);
        assert(pthread_create(&threads[index], NULL, moveWorker, &workers[index]) == 0);
    }

    assert(pthread_mutex_lock(&startMutex) == 0);
    while (waiting != WORKERS)
        assert(pthread_cond_wait(&startCondition, &startMutex) == 0);
    started = 1;
    assert(pthread_cond_broadcast(&startCondition) == 0);
    assert(pthread_mutex_unlock(&startMutex) == 0);

    for (unsigned index = 0; index < WORKERS; ++index)
        assert(pthread_join(threads[index], NULL) == 0);

    char results[WORKERS][PATH_MAX];
    for (unsigned index = 0; index < WORKERS; ++index) {
        assert(workers[index].status == noErr);
        assert(FSRefMakePath(&workers[index].result, (UInt8 *)results[index], PATH_MAX) == noErr);
        char content[64];
        snprintf(content, sizeof(content), "incoming document %u", index);
        assertFile(results[index], content);
        for (unsigned previous = 0; previous < index; ++previous)
            assert(strcmp(results[previous], results[index]) != 0);
        char directory[PATH_MAX];
        snprintf(directory, sizeof(directory), "%s/incoming-%u", home, index);
        assert(rmdir(directory) == 0);
    }

    for (unsigned index = 0; index < WORKERS; ++index)
        assert(unlink(results[index]) == 0);

    snprintf(path, sizeof(path), "%s/report.txt", trash);
    assertFile(path, "existing base document");
    assertFile(pidCollision, "existing PID document");
    char linkTarget[64];
    ssize_t linkLength = readlink(linkCollision, linkTarget, sizeof(linkTarget));
    assert(linkLength == strlen("missing-target"));
    assert(memcmp(linkTarget, "missing-target", (size_t)linkLength) == 0);
    assert(unlink(path) == 0);
    assert(unlink(pidCollision) == 0);
    assert(unlink(linkCollision) == 0);
    assert(rmdir(trash) == 0);
    assert(rmdir(home) == 0);
    puts("TRASH NO REPLACE PASS concurrent=8 existing=2 dangling-symlink=1 ordinary-result=1 ordinary-null-result=1");
    return 0;
}
