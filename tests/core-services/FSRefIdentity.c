/* SDK control: every file is created beneath a disposable argv[1]. */
#include <CoreServices/CoreServices.h>
#include <assert.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

static void writeFile(const char *path, const char *text) {
    int fd = open(path, O_CREAT | O_EXCL | O_WRONLY, 0600);
    assert(fd >= 0);
    assert(write(fd, text, strlen(text)) == (ssize_t)strlen(text));
    assert(close(fd) == 0);
}

static void expectPath(const FSRef *ref, const char *expected) {
    UInt8 path[PATH_MAX];
    assert(FSRefMakePath(ref, path, sizeof(path)) == noErr);
    assert(strcmp((const char *)path, expected) == 0);
}

static pthread_mutex_t startMutex = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t startCondition = PTHREAD_COND_INITIALIZER;
static unsigned waiting;
static int started;

struct Worker {
    char path[PATH_MAX];
    FSRef ref;
};

static void *createReference(void *raw) {
    struct Worker *worker = raw;
    assert(pthread_mutex_lock(&startMutex) == 0);
    ++waiting;
    assert(pthread_cond_broadcast(&startCondition) == 0);
    while (!started)
        assert(pthread_cond_wait(&startCondition, &startMutex) == 0);
    assert(pthread_mutex_unlock(&startMutex) == 0);

    assert(FSPathMakeRef((const UInt8 *)worker->path, &worker->ref, NULL) == noErr);
    expectPath(&worker->ref, worker->path);
    return NULL;
}

int main(int argc, char **argv) {
    assert(argc == 2);
    char root[PATH_MAX], original[PATH_MAX], renamed[PATH_MAX], link[PATH_MAX];
    assert(snprintf(root, sizeof(root), "%s/fsref-identity.XXXXXX", argv[1]) < sizeof(root));
    assert(mkdtemp(root) != NULL);
    assert(snprintf(original, sizeof(original), "%s/original.txt", root) < sizeof(original));
    assert(snprintf(renamed, sizeof(renamed), "%s/renamed.txt", root) < sizeof(renamed));
    writeFile(original, "original identity");

    FSRef ref, renamedRef, directoryRef;
    Boolean isDirectory = false;
    assert(FSPathMakeRef((const UInt8 *)original, &ref, &isDirectory) == noErr);
    assert(!isDirectory);
    puts("FSREF ENTER host-backed path roundtrip");
    fflush(stdout);
    expectPath(&ref, original);
    assert(FSPathMakeRef((const UInt8 *)root, &directoryRef, &isDirectory) == noErr);
    assert(isDirectory);
    expectPath(&directoryRef, root);

    const UniChar newName[] = {'r','e','n','a','m','e','d','.','t','x','t'};
    assert(FSRenameUnicode(&ref, sizeof(newName) / sizeof(newName[0]), newName, kTextEncodingUnknown, &renamedRef) == noErr);
    expectPath(&ref, renamed);
    expectPath(&renamedRef, renamed);
    assert(access(original, F_OK) == -1 && errno == ENOENT);

    /* Deleting and replacing the name must not retarget an existing FSRef. */
    assert(unlink(renamed) == 0);
    UInt8 output[PATH_MAX];
    memset(output, 0x5a, sizeof(output));
    assert(FSRefMakePath(&ref, output, sizeof(output)) == fnfErr);
    assert(output[0] == 0x5a);
    writeFile(renamed, "replacement identity");
    assert(FSRefMakePath(&ref, output, sizeof(output)) == fnfErr);
    assert(FSRefMakePath(&renamedRef, output, sizeof(output)) == fnfErr);
    FSRef replacement;
    assert(FSPathMakeRef((const UInt8 *)renamed, &replacement, NULL) == noErr);
    expectPath(&replacement, renamed);

    assert(snprintf(link, sizeof(link), "%s/link.txt", root) < sizeof(link));
    assert(symlink("renamed.txt", link) == 0);
    FSRef linkRef, targetRef;
    assert(FSPathMakeRef((const UInt8 *)link, &linkRef, NULL) == noErr);
    expectPath(&linkRef, link);
    assert(FSPathMakeRefWithOptions((const UInt8 *)link, 0, &targetRef, NULL) == noErr);
    expectPath(&targetRef, renamed);
    assert(unlink(link) == 0);
    assert(FSRefMakePath(&linkRef, output, sizeof(output)) == fnfErr);
    expectPath(&targetRef, renamed);

    struct Worker workers[8];
    pthread_t threads[8];
    for (unsigned i = 0; i < 8; ++i) {
        assert(snprintf(workers[i].path, sizeof(workers[i].path), "%s/worker-%u", root, i) < sizeof(workers[i].path));
        writeFile(workers[i].path, "thread identity");
        assert(pthread_create(&threads[i], NULL, createReference, &workers[i]) == 0);
    }
    assert(pthread_mutex_lock(&startMutex) == 0);
    while (waiting != 8)
        assert(pthread_cond_wait(&startCondition, &startMutex) == 0);
    started = 1;
    assert(pthread_cond_broadcast(&startCondition) == 0);
    assert(pthread_mutex_unlock(&startMutex) == 0);

    for (unsigned i = 0; i < 8; ++i) {
        assert(pthread_join(threads[i], NULL) == 0);
        expectPath(&workers[i].ref, workers[i].path);
        assert(unlink(workers[i].path) == 0);
    }

    /* Repeated references to one identity must not evict existing references. */
    for (unsigned i = 0; i < 250; ++i) {
        FSRef repeated;
        assert(FSPathMakeRef((const UInt8 *)renamed, &repeated, NULL) == noErr);
    }
    expectPath(&replacement, renamed);

    /* More than 200 distinct live identities safely expire the oldest entry. */
    struct Worker bounded[201];
    for (unsigned i = 0; i < 201; ++i) {
        assert(snprintf(bounded[i].path, sizeof(bounded[i].path), "%s/bounded-%u", root, i) < sizeof(bounded[i].path));
        writeFile(bounded[i].path, "bounded identity");
        assert(FSPathMakeRef((const UInt8 *)bounded[i].path, &bounded[i].ref, NULL) == noErr);
    }
    assert(FSRefMakePath(&bounded[0].ref, output, sizeof(output)) == fnfErr);
    expectPath(&bounded[200].ref, bounded[200].path);
    for (unsigned i = 0; i < 201; ++i)
        assert(unlink(bounded[i].path) == 0);

    FSRef invalid = {{0}};
    assert(FSRefMakePath(&invalid, output, sizeof(output)) == fnfErr);
    assert(unlink(renamed) == 0);
    assert(rmdir(root) == 0);
    puts("FSREF IDENTITY PASS host-backed roundtrip directory original-after-rename stale replacement symlink-follow concurrency reused-identity bounded-eviction invalid-ref");
    return 0;
}
