// Copyright (C) 2026 Lubos Dolezel
//
// an Apple event handler that runs the run loop again, as one that shows a modal
// panel does, receives the events that arrived with its own and runs the blocks queued after them.
// The test spawns itself as the receiver and sends it two events before the receiver runs its loop;
// the handler of the first runs the loop until the second event and a block have been handled.
// Needs launchservicesd.
#include <CoreServices/CoreServices.h>
#include <spawn.h>
#include <stdio.h>
#include <sys/wait.h>
#include <unistd.h>

#define EVENT_CLASS 'oriT'

extern char** environ;

static Boolean g_secondHandled;
static Boolean g_blockRan;
static Boolean g_secondDuringFirst;
static Boolean g_blockDuringFirst;

static OSErr handleFirst(const AppleEvent* event, AppleEvent* reply, SRefCon refcon)
{
	CFAbsoluteTime deadline = CFAbsoluteTimeGetCurrent() + 10;
	while (!(g_secondHandled && g_blockRan) && CFAbsoluteTimeGetCurrent() < deadline)
		CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.1, false);

	g_secondDuringFirst = g_secondHandled;
	g_blockDuringFirst = g_blockRan;
	CFRunLoopStop(CFRunLoopGetMain());
	return noErr;
}

static OSErr handleSecond(const AppleEvent* event, AppleEvent* reply, SRefCon refcon)
{
	g_secondHandled = true;
	return noErr;
}

static int receive(void)
{
	AEInstallEventHandler(EVENT_CLASS, 'frst', handleFirst, 0, false);
	AEInstallEventHandler(EVENT_CLASS, 'scnd', handleSecond, 0, false);
	// Both events arrive while the run loop does not run.
	sleep(3);
	CFRunLoopPerformBlock(CFRunLoopGetMain(), kCFRunLoopCommonModes, ^{
		g_blockRan = true;
	});
	CFRunLoopRunInMode(kCFRunLoopDefaultMode, 30, false);

	int failures = 0;
	if (!g_secondDuringFirst) {
		printf("FAIL: the second event %s\n", g_secondHandled ? "waited for the first handler" : "was not handled");
		failures++;
	}
	if (!g_blockDuringFirst) {
		printf("FAIL: the block queued after the events %s\n", g_blockRan ? "waited for the first handler" : "did not run");
		failures++;
	}
	printf(failures ? "FAILED (%d)\n" : "PASSED\n", failures);
	return failures != 0;
}

static OSErr sendEvent(pid_t pid, AEEventID eventID)
{
	AEDesc target;
	AppleEvent event;
	AECreateDesc(typeKernelProcessID, &pid, sizeof(pid), &target);
	AECreateAppleEvent(EVENT_CLASS, eventID, &target, kAutoGenerateReturnID, kAnyTransactionID, &event);
	AEDisposeDesc(&target);

	OSErr err = AESendMessage(&event, NULL, kAENoReply | kAENeverInteract, kAEDefaultTimeout);
	AEDisposeDesc(&event);
	return err;
}

int main(int argc, char** argv)
{
	if (argc > 1)
		return receive();

	pid_t pid;
	char* args[] = { argv[0], "receive", NULL };
	if (posix_spawn(&pid, argv[0], NULL, NULL, args, environ) != 0) {
		printf("FAIL: cannot spawn the receiver\n");
		return 1;
	}

	// The receiver can be found once it has announced itself to launchservicesd.
	OSErr err;
	for (int attempt = 0; (err = sendEvent(pid, 'frst')) != noErr && attempt < 100; attempt++)
		usleep(100000);
	if (err == noErr)
		err = sendEvent(pid, 'scnd');
	if (err != noErr)
		printf("FAIL: sending to the receiver: %d\n", err);

	int status = 0;
	waitpid(pid, &status, 0);
	return err != noErr || !WIFEXITED(status) || WEXITSTATUS(status) != 0;
}
