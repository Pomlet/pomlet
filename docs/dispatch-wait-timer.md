# Cancel pending wait timers when a thread is unblocked

Word759 terminated at libdispatch `_dispatch_sema4_wait+0x8b` (`ud2`), while
NSFileCoordinator waited for its first intent reply, before invoking the accessor.
The public call passes DISPATCH_TIME_FOREVER. Disassembly stores the Mach return
at rbp-0xc; the captured stack word implies 49/KERN_OPERATION_TIMED_OUT. Register
rax 1 at the trap is only the synthesized `kr != 0` boolean. It is not the error
code. This was the internal Mach-error guard, not the invalid-name/use-after-free
guard. No Office code was replaced or bypassed.

The unchanged public SDK reproducer passes ordinary forever waits and actual
short timed expirations, then fails after an early-signalled timed wait followed
on the same thread by a new forever wait. Native macOS passes. The duct-tape
thread_unblock implementation omitted the existing XNU wait-timer cancellation
in sched_prim.c: an expired timer can consequently wake a later untimed wait.

The patch ports that small cancellation block only. Callers already hold the
thread lock. It decrements wait_timer_active only when timer_call_cancel removed
a queued timer, and always clears wait_timer_is_set. An in-flight timer callback
retains its active accounting and tests the cleared flag under the same thread
lock. Existing wait-result assignment and resume behavior remain unchanged.
Dispatch continues to enforce real Mach errors; no return-code suppression or
fake signalling is added.

## Regression

`tests/dispatch/WaitTimerSDK.swift` is compiled against the untouched macOS SDK.
It exercises 32 same-thread sequences: ordinary delayed forever signalling,
actual timed expiration then a new forever wait, and early timed signalling
then a new forever wait whose signal is later than the prior deadline. The
managed 100ms/200ms deadlines tolerate scheduling delays; a genuinely expired
early-wait attempt is recorded rather than falsely asserted successful. At least
eight actual early-success and eight expiration sequences must complete.

Native original and managed fixtures PASS. Original Darling is RED at the first
early-success→forever sequence. The parent verified the canonical candidate daemon SHA and exact managed binary;
Darling passes early=10 expired=11 with shell exit 0. Baseline RED, native PASS and
candidate PASS establish the public semaphore regression.
A separate `tests/diagnostics/FileCoordinatorReadSDK.swift` uses an owned temporary
file and serial OperationQueue. Native passes; Darling still hangs before its accessor and reaches the
eight-second completion timeout after the guarded daemon restart. Its XPC
bootstrap/service issue is independent of semaphore correctness and remains a
separate diagnostic, not the timer-fix acceptance gate.

## Build provenance and runtime boundary

Baseline native daemon SHA d02111db5f4ad55ffae84845ae7f72def78e012bfdfc2f35ba14e5448994b226
matches the running daemon and cached ELF. Only thread.c.o changes among 92
members of the copied duct-tape archive; unchanged cached native server objects
are relinked. manifest.json records exact source/archive/ELF hashes. Builds use
the shared lock, two CPUs and 3 GiB memory/swap. No downloads are required.

An isolated owned runtime used a local snapshot of the existing rootless container,
its same privilege profile and a fresh scratch prefix. The daemon/launchd started,
but launchctl bootstrap did not create shellspawn, preventing a normal SDK gate.
Current cached framework/provider copies did not repair this unrelated setup.
The owned container is stopped. Baseline libraries, daemon and documents were not modified by this agent.
The parent subsequently backed up and atomically replaced the canonical owned
daemon, restarted its existing configuration and verified the candidate gate.
No rollback was needed. The separate coordinator callback timeout remains.

## Guarded replacement procedure for the parent

1. Confirm no Word/probe/debugger process is live in the owned canonical runtime.
2. Save its existing native daemon, SHA, permissions and current prefix/namespace
   configuration. Verify baseline SHA matches the manifest.
3. Stop only that runtime's own daemon/launchd using the established Darling
   shutdown procedure. Do not restart unrelated sessions or change IPC isolation.
4. Stage the candidate beside the executable and atomically rename it into place,
   preserving executable mode. Start the same prefix under the same configuration.
5. Verify `/proc/DAEMON_PID/exe` SHA matches the candidate. Run the unchanged SDK
   semaphore binary; require explicit SEMAPHORE PASS and successful process exit.
6. If startup or the gate fails, stop only the candidate owned daemon, atomically
   restore the backup and restart the prior configuration. Retain exact diagnostics.
7. Keep file-coordination diagnostic results separate. Actual Word retry is the
   next workflow proof, after the independent semaphore gate passes.
