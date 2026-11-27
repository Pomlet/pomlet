//
// An in-process exception handler suspends the faulting thread before it replies, as crash reporters
// do to sample it. The faulting thread waits in exception delivery, which counts as stopped, so
// thread_suspend() and thread_get_state() return instead of waiting for it to stop; without that the
// test hangs until the runner's timeout.

#include <mach/mach.h>
#include <pthread.h>
#include <stdio.h>
#include <unistd.h>

static volatile thread_act_t faulting = MACH_PORT_NULL;

static void* fault(void* arg) {
	(void)arg;
	faulting = mach_thread_self();
	*(volatile int*)8 = 1;
	return NULL;
}

int main(void) {
	setvbuf(stdout, NULL, _IONBF, 0);

	mach_port_t port;
	kern_return_t kr = mach_port_allocate(mach_task_self(), MACH_PORT_RIGHT_RECEIVE, &port);
	if (kr == KERN_SUCCESS)
		kr = mach_port_insert_right(mach_task_self(), port, port, MACH_MSG_TYPE_MAKE_SEND);
	if (kr == KERN_SUCCESS)
		kr = task_set_exception_ports(mach_task_self(), EXC_MASK_BAD_ACCESS, port, EXCEPTION_DEFAULT, THREAD_STATE_NONE);
	if (kr != KERN_SUCCESS) {
		printf("FAIL: exception port setup returned %d\n", kr);
		return 1;
	}

	pthread_t thread;
	pthread_create(&thread, NULL, fault, NULL);

	struct {
		mach_msg_header_t header;
		char body[1024];
	} message;
	kr = mach_msg(&message.header, MACH_RCV_MSG, 0, sizeof(message), port, MACH_MSG_TIMEOUT_NONE, MACH_PORT_NULL);
	if (kr != KERN_SUCCESS) {
		printf("FAIL: receiving the exception returned %d\n", kr);
		return 1;
	}

	kr = thread_suspend(faulting);
	if (kr != KERN_SUCCESS) {
		printf("FAIL: thread_suspend returned %d\n", kr);
		_exit(1);
	}

	x86_thread_state64_t state;
	mach_msg_type_number_t count = x86_THREAD_STATE64_COUNT;
	kr = thread_get_state(faulting, x86_THREAD_STATE64, (thread_state_t)&state, &count);
	if (kr != KERN_SUCCESS) {
		printf("FAIL: thread_get_state returned %d\n", kr);
		_exit(1);
	}

	printf("PASS: the handler suspended and inspected the faulting thread\n");
	_exit(0);
}
