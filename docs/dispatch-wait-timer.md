# Cancel pending wait timers when a thread is unblocked

A `DISPATCH_TIME_FOREVER` semaphore wait could trap in libdispatch's
`_dispatch_sema4_wait` with `ud2`. That is libdispatch's internal Mach-error
guard: the underlying semaphore wait returned 49/KERN_OPERATION_TIMED_OUT even
though no timeout was requested. It is not the invalid-name/use-after-free guard.
The failure was first seen while NSFileCoordinator waited for its first intent
reply.

The unchanged public SDK reproducer passes ordinary forever waits and actual
short timed expirations, then fails after an early-signalled timed wait followed
on the same thread by a new forever wait. Native macOS passes. The duct-tape
`thread_unblock` implementation in darlingserver
(`src/external/darlingserver/duct-tape/src/thread.c`) omitted the XNU
wait-timer cancellation from `sched_prim.c`: an expired timer could consequently
wake a later untimed wait.

The fix adds only that cancellation block. Callers already hold the thread lock.
It decrements `wait_timer_active` only when `timer_call_cancel` removed a queued
timer, and always clears `wait_timer_is_set`. An in-flight timer callback retains
its active accounting and tests the cleared flag under the same thread lock.
Existing wait-result assignment and resume behavior remain unchanged. Dispatch
continues to enforce real Mach errors; no return-code suppression or fake
signalling is added.

## Regression

`tests/dispatch/WaitTimerSDK.swift` is compiled against the untouched macOS SDK.
It exercises 32 same-thread sequences: ordinary delayed forever signalling,
actual timed expiration then a new forever wait, and early timed signalling
then a new forever wait whose signal is later than the prior deadline. The
managed 100ms/200ms deadlines tolerate scheduling delays; a genuinely expired
early-wait attempt is recorded rather than falsely asserted successful. At least
eight actual early-success and eight expiration sequences must complete, and the
fixture prints SEMAPHORE PASS.

Native macOS passes. The previous darlingserver fails at the first
early-success→forever sequence; the fixed daemon passes. Replacing darlingserver
requires restarting the Darling runtime that uses it.

`tests/diagnostics/FileCoordinatorReadSDK.swift` uses an owned temporary file and
serial OperationQueue. Native passes; Darling still hangs before its accessor and
reaches the eight-second completion timeout. That XPC bootstrap/service issue is
independent of semaphore correctness and is a separate diagnostic, not this
fix's acceptance test.
