#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

int main(void) {
    if (!getenv("POMLET_OWNED_CACHE_PREFIX") || access("/private/var/db/pomlet-owned-cache-marker", F_OK)) return 2;
    char path[] = "/private/tmp/pomlet-cache-hint-XXXXXX";
    int fd = mkstemp(path);
    if (fd < 0) return 2;
    const char content[] = "owned-cache-hint-data";
    int passed = write(fd, content, sizeof(content)) == sizeof(content) && lseek(fd, 3, SEEK_SET) == 3;
    int flags = fcntl(fd, F_GETFL);

    errno = 0;
    int enabled = fcntl(fd, F_NOCACHE, 1), enableError = errno;
    char readback[4] = {0};
    passed &= enabled == 0 && lseek(fd, 0, SEEK_CUR) == 3 && fcntl(fd, F_GETFL) == flags;
    passed &= read(fd, readback, sizeof(readback)) == sizeof(readback) && !memcmp(readback, content + 3, sizeof(readback));
    errno = 0;
    int disabled = fcntl(fd, F_NOCACHE, 0), disableError = errno;
    passed &= disabled == 0 && lseek(fd, 0, SEEK_CUR) == 7 && fcntl(fd, F_GETFL) == flags;
    errno = 0;
    int invalid = fcntl(-1, F_NOCACHE, 1), invalidError = errno;
    passed &= invalid == -1 && invalidError == EBADF;
    printf("FILE CACHE HINT enabled=%d enableError=%d disabled=%d disableError=%d invalid=%d invalidError=%d passed=%d\n",
        enabled, enableError, disabled, disableError, invalid, invalidError, passed);
    passed &= close(fd) == 0;
    passed &= unlink(path) == 0;
    return passed ? 0 : 1;
}
