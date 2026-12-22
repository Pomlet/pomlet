# Wait-to-suspend handoff

`thread_block_parameter` used to release the scheduler lock after checking
`TH_WAIT`, before calling the suspension hook. A wake in that gap cleared the
wait and called `Thread::resume` while `_suspended` was false. That resume was
discarded, leaving the thread asleep after the hook finally published suspension.

The duct-tape mutex now exposes an internal unlock-for-suspend operation. It
releases logical ownership and wakes the existing queued waiter as usual, but
returns the still-held native queue lock. The existing suspension hook releases
that lock after publishing suspension. A waker cannot acquire the scheduler lock
and consume the wake in the intervening gap. The hook ABI is unchanged.

## Regression

Build `darlingserver_wait_handoff_test` explicitly with the existing CMake build,
then run the native executable in the Linux build environment. Its source is
`src/external/darlingserver/duct-tape/tests/wait-handoff.c`. It compiles the real
thread and mutex translation units, substituting only the server hooks and
unreached logging/panic/timer dependencies. It forces the boundary signal 1,000
times and also checks an already-awakened wait.

The previous thread implementation fails the boundary assertion; this change
passes. A real SDK Mach receive returns `MACH_RCV_TIMED_OUT` after approximately
30 ms. The existing `tests/dispatch/WaitTimerSDK.swift` binary passes its 32
sequences (`early=10`, `expired=11`) against the fixed daemon.

## Limits

This proves the boundary regression and working timed waits. It does not
establish the cause of every daemon stall or a long-duration stability result.
Timer-queue publication races remain a separate investigation.
