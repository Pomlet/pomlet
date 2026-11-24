#include <stdio.h>
#include <bsm/audit_session.h>
#include <errno.h>
#include <unistd.h>

int main(void) {
    alarm(5);
    setbuf(stdout, NULL);

    const int flags[] = {0, AU_SDEVF_NONBLOCK, AU_SDEVF_ALLSESSIONS,
        AU_SDEVF_NONBLOCK | AU_SDEVF_ALLSESSIONS};
    for (unsigned i = 0; i < sizeof(flags) / sizeof(flags[0]); ++i) {
        errno = 0;
        au_sdev_handle_t *device = au_sdev_open(flags[i]);
        int error = errno;
        printf("Audit session flags=%x unavailable=%d errno=%d\n",
            flags[i], device == NULL, error);
        if (device) au_sdev_close(device);
        if (device || error != ENOTSUP) return 2;
    }

    return 0;
}
