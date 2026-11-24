/* SDK control for atomic rename primitives; all files live under argv[1]. */
#include <assert.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

static void createFile(int parent, const char *name, const char *text) {
    int fd = openat(parent, name, O_CREAT | O_EXCL | O_WRONLY, 0600);
    assert(fd >= 0);
    size_t size = strlen(text);
    assert(write(fd, text, size) == (ssize_t)size);
    assert(close(fd) == 0);
}

static void checkFile(int parent, const char *name, const char *text) {
    char bytes[64];
    int fd = openat(parent, name, O_RDONLY);
    assert(fd >= 0);
    ssize_t size = read(fd, bytes, sizeof(bytes));
    assert(size == strlen(text) && memcmp(bytes, text, (size_t)size) == 0);
    assert(close(fd) == 0);
}

int main(int argc, char **argv) {
    assert(argc == 2);
    char root[PATH_MAX];
    assert(snprintf(root, sizeof(root), "%s/rename-exclusive.XXXXXX", argv[1]) < sizeof(root));
    assert(mkdtemp(root));
    int parent = open(root, O_RDONLY | O_DIRECTORY);
    assert(parent >= 0);
    createFile(parent, "source", "new document");
    createFile(parent, "destination", "old document");
    errno = 0;
    assert(renameatx_np(parent, "source", parent, "destination", RENAME_EXCL) == -1);
    assert(errno == EEXIST);
    checkFile(parent, "source", "new document");
    checkFile(parent, "destination", "old document");

    char danglingPath[PATH_MAX];
    assert(snprintf(danglingPath, sizeof(danglingPath), "%s/dangling", root) < sizeof(danglingPath));
    assert(symlink("missing", danglingPath) == 0);
    struct stat danglingStat;
    assert(fstatat(parent, "dangling", &danglingStat, AT_SYMLINK_NOFOLLOW) == 0);
    assert(S_ISLNK(danglingStat.st_mode));
    errno = 0;
    assert(renameatx_np(parent, "source", parent, "dangling", RENAME_EXCL) == -1);
    assert(errno == EEXIST);
    char target[32];
    assert(readlinkat(parent, "dangling", target, sizeof(target)) == strlen("missing"));
    assert(memcmp(target, "missing", strlen("missing")) == 0);
    checkFile(parent, "source", "new document");

    assert(renameatx_np(parent, "source", parent, "moved", RENAME_EXCL) == 0);
    checkFile(parent, "moved", "new document");
    assert(faccessat(parent, "source", F_OK, 0) == -1);
    assert(errno == ENOENT);

    assert(mkdirat(parent, "directory-source", 0700) == 0);
    assert(mkdirat(parent, "directory-destination", 0700) == 0);
    errno = 0;
    assert(renameatx_np(parent, "directory-source", parent, "directory-destination", RENAME_EXCL) == -1);
    assert(errno == EEXIST);
    assert(renameatx_np(parent, "directory-source", parent, "directory-moved", RENAME_EXCL) == 0);

    /* The existing plain rename path must retain replacement semantics. */
    assert(renameatx_np(parent, "moved", parent, "destination", 0) == 0);
    checkFile(parent, "destination", "new document");
    assert(unlinkat(parent, "destination", 0) == 0);
    assert(unlinkat(parent, "dangling", 0) == 0);
    assert(unlinkat(parent, "directory-destination", AT_REMOVEDIR) == 0);
    assert(unlinkat(parent, "directory-moved", AT_REMOVEDIR) == 0);
    assert(close(parent) == 0);
    assert(rmdir(root) == 0);
    puts("RENAME EXCLUSIVE PASS file-collision symlink-collision directory-collision success relative-fd replace");
    return 0;
}
