// A PF_LOCAL datagram sent to a receiver whose buffer is full
// fails with ENOBUFS at once on XNU instead of waiting for the receiver to
// read (Linux's default). syslogd deadlocked on this: it waited for
// aslmanager, which waited for room in /var/run/syslog.
//   just darling-test tests/network/LocalDatagramFull.c
#include <errno.h>
#include <stdio.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/uio.h>
#include <sys/un.h>
#include <unistd.h>

static int failures;

static void check(int ok, const char* what)
{
	printf("%s: %s\n", ok ? "PASS" : "FAIL", what);
	if (!ok)
		failures++;
}

static int fill(int fd, const struct sockaddr_un* address)
{
	char message[64] = "message";

	for (int sent = 0; sent < 100000; sent++) {
		ssize_t ret = address
			? sendto(fd, message, sizeof(message), 0, (const struct sockaddr*) address, sizeof(*address))
			: send(fd, message, sizeof(message), 0);

		if (ret < 0)
			return errno;
	}

	return 0;
}

int main(void)
{
	setvbuf(stdout, NULL, _IONBF, 0);
	alarm(20);

	int pair[2];
	char buffer[64];
	check(socketpair(AF_UNIX, SOCK_DGRAM, 0, pair) == 0, "socketpair");
	check(fill(pair[0], NULL) == ENOBUFS, "send to a full connected peer fails with ENOBUFS");

	check(recv(pair[1], buffer, sizeof(buffer), 0) == sizeof(buffer), "receiver reads one datagram");
	check(send(pair[0], "again", 5, 0) == 5, "send succeeds once there is room");
	check(send(pair[0], "full", 4, 0) < 0 && errno == ENOBUFS, "send fails again when full");

	struct iovec iov = { .iov_base = "message", .iov_len = 7 };
	struct msghdr msg = { .msg_iov = &iov, .msg_iovlen = 1 };
	check(sendmsg(pair[0], &msg, 0) < 0 && errno == ENOBUFS, "sendmsg fails with ENOBUFS");
	check(send(pair[0], "full", 4, MSG_DONTWAIT) < 0 && errno == ENOBUFS, "MSG_DONTWAIT also reports ENOBUFS");

	struct sockaddr_un address = { .sun_family = AF_UNIX };
	snprintf(address.sun_path, sizeof(address.sun_path), "/tmp/local-datagram-full.%d", getpid());
	unlink(address.sun_path);

	int receiver = socket(AF_UNIX, SOCK_DGRAM, 0);
	int sender = socket(AF_UNIX, SOCK_DGRAM, 0);
	check(bind(receiver, (struct sockaddr*) &address, sizeof(address)) == 0, "bind receiver");
	check(fill(sender, &address) == ENOBUFS, "sendto a full bound receiver fails with ENOBUFS");
	unlink(address.sun_path);

	int stream[2];
	check(socketpair(AF_UNIX, SOCK_STREAM, 0, stream) == 0, "stream socketpair");
	check(send(stream[0], "stream", 6, 0) == 6, "stream sends are unaffected");

	return failures != 0;
}
