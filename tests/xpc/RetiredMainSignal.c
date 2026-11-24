/* External-signal probe for a dispatch_main process, independent of the SDK. */
typedef void *dispatch_queue_t;
extern dispatch_queue_t dispatch_get_global_queue(long, unsigned long);
extern void dispatch_async_f(dispatch_queue_t, void *, void (*)(void *));
extern void dispatch_main(void) __attribute__((noreturn));
extern void (*signal(int, void (*)(int)))(int);
extern long write(int, const void *, unsigned long);
extern unsigned int sleep(unsigned int);
extern void _exit(int) __attribute__((noreturn));

static void received(int number)
{
    (void)number;
    write(1, "SIGNAL_DELIVERED\n", 17);
    _exit(0);
}

static void worker(void *context)
{
    (void)context;
    for (;;)
        sleep(1);
}

int main(int argc, char **argv)
{
    /* Darwin SIGUSR1 is 30; SIGTERM is 15 on both Darwin and Linux. */
    signal(30, received);
    if (argc < 2 || argv[1][0] != 'd')
        signal(15, received);
    dispatch_async_f(dispatch_get_global_queue(0, 0), 0, worker);
    write(1, "READY\n", 6);
    dispatch_main();
}
