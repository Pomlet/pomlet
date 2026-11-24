#include <CoreFoundation/CoreFoundation.h>
#include <sys/socket.h>
#include <signal.h>
#include <unistd.h>
#include <assert.h>
#include <stdio.h>
#include <errno.h>

static volatile sig_atomic_t brokenPipes;
static void countBrokenPipe(int signalNumber) { brokenPipes++; }

int main(void) {
    int direct[2];
    assert(socketpair(AF_UNIX, SOCK_STREAM, 0, direct) == 0);
    close(direct[1]);
    signal(SIGPIPE, countBrokenPipe);
    UInt8 directByte = 1;
    assert(send(direct[0], &directByte, 1, MSG_NOSIGNAL) == -1 && errno == EPIPE);
    assert(brokenPipes == 0);
    assert(send(direct[0], &directByte, 1, 0) == -1 && errno == EPIPE);
    assert(brokenPipes == 1);
    close(direct[0]);

    signal(SIGPIPE, SIG_DFL);
    int pair[2];
    assert(socketpair(AF_UNIX, SOCK_STREAM, 0, pair) == 0);
    CFWriteStreamRef stream = NULL;
    CFStreamCreatePairWithSocket(NULL, pair[0], NULL, &stream);
    assert(stream != NULL);
    assert(CFWriteStreamOpen(stream));
    close(pair[1]);
    fprintf(stderr, "writing to closed socket stream\n");
    UInt8 byte = 1;
    CFIndex written = CFWriteStreamWrite(stream, &byte, 1);
    CFStreamError error = CFWriteStreamGetError(stream);
    fprintf(stderr, "write=%ld domain=%ld error=%d\n", (long)written, (long)error.domain, error.error);
    assert(written == -1 && error.domain == kCFStreamErrorDomainPOSIX && error.error == EPIPE);
    CFWriteStreamClose(stream);
    CFRelease(stream);
    close(pair[0]);
    puts("PASS closed socket stream reports EPIPE without SIGPIPE");
    return 0;
}
