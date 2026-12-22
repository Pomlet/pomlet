#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <string.h>
#include <sys/un.h>
#include <unistd.h>
#include "../../src/startup/mldr/elfcalls/elfcalls.h"
#include <darlingserver/rpc.h>

struct sockaddr_un __dserver_socket_address_data;
int __dserver_main_thread_socket_fd = -1;

__attribute__((visibility("default")))
int pomlet_false_exec(struct elf_calls *calls) {
    memcpy(&__dserver_socket_address_data, calls->dserver_socket_address(), sizeof(__dserver_socket_address_data));
    __dserver_main_thread_socket_fd = calls->dserver_per_thread_socket();
    int listener[2];
    if (pipe2(listener, O_CLOEXEC)) return -errno;
    int result = dserver_rpc_checkout(listener[0], true);
    close(listener[0]);
    close(listener[1]);
    if (result) return result;

    // Let the server observe this owned pipe's HUP before the next checkin.
    usleep(100000);
    int stack;
    return dserver_rpc_checkin(false, &stack, -1);
}
