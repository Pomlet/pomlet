#ifndef POMLET_STARTUP_SOURCE
#define POMLET_STARTUP_SOURCE "../../src/startup/darling.c"
#endif

#define main pomlet_startup_main
#include POMLET_STARTUP_SOURCE
#undef main

int main(int argc, char **argv)
{
    if (argc != 2 && argc != 3)
        return 2;

    uid_t effectiveUid = geteuid();
    gid_t effectiveGid = getegid();
    prefix = argv[1];
    g_originalUid = argc == 3 ? (uid_t)strtoul(argv[2], NULL, 10) : getuid();
    g_originalGid = argc == 3 ? (gid_t)strtoul(argv[2], NULL, 10) : getgid();
    ensurePrefixTemporaryDirectory();

    if (geteuid() != effectiveUid || getegid() != effectiveGid)
        return 3;

    return 0;
}
