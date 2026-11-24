#include <sys/event.h>
#include <stdio.h>
#include <unistd.h>

static int check(unsigned short initialState, unsigned short updateState, int resume)
{
    int queue = kqueue();
    if (queue < 0)
        return 1;
    struct kevent64_s timer = {
        .ident = 1,
        .filter = EVFILT_TIMER,
        .flags = EV_ADD | initialState | EV_ONESHOT,
        .fflags = NOTE_NSECONDS,
        .data = 5LL * 1000000000,
    };
    if (kevent64(queue, &timer, 1, NULL, 0, 0, NULL) < 0)
        return 1;
    timer.flags = EV_ADD | updateState | EV_ONESHOT;
    timer.data = 10 * 1000000;
    timer.udata = 42;
    if (kevent64(queue, &timer, 1, NULL, 0, 0, NULL) < 0)
        return 1;
    struct kevent64_s event = {0};
    struct timespec timeout = { .tv_nsec = 200 * 1000000 };
    if (resume) {
        struct timespec quiet = { .tv_nsec = 30 * 1000000 };
        if (kevent64(queue, NULL, 0, &event, 1, 0, &quiet) != 0)
            return 1;
        // Enabling alone preserves the previously stored timer parameters.
        timer.flags = EV_ENABLE;
        timer.data = 5LL * 1000000000;
        timer.udata = 99;
        if (kevent64(queue, &timer, 1, NULL, 0, 0, NULL) < 0)
            return 1;
    }
    int count = kevent64(queue, NULL, 0, &event, 1, 0, &timeout);
    printf("KQUEUE TIMER UPDATE initial=%u update=%u resume=%d count=%d ident=%llu udata=%llu\n",
        initialState, updateState, resume, count, (unsigned long long)event.ident, (unsigned long long)event.udata);
    close(queue);
    return count == 1 && event.ident == 1 && event.udata == 42 ? 0 : 1;
}

int main(void)
{
    setbuf(stdout, NULL);
    int failed = check(EV_ENABLE, EV_ENABLE, 0);
    failed |= check(EV_DISABLE, EV_ENABLE, 0);
    failed |= check(EV_ENABLE, EV_DISABLE, 1);
    failed |= check(EV_ENABLE, 0, 0);
    return failed;
}
