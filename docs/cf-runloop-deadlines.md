# CoreFoundation run-loop deadlines

Darling previously depended on dispatch or Mach timer messages to wake an
indefinite Mach receive. `NSRunLoop.runUntilDate` could remain blocked after its
finite date even though Foundation converted that date to a relative duration
correctly.

The Darling receive now uses the earlier of the run deadline and the mode's next
timer deadline. Positive remaining intervals round up to milliseconds; values
above the finite Mach timeout range are capped below its infinity sentinel.
An expired deadline uses an immediate receive, while an infinite run with no
timer retains an infinite receive. When receive times out without a port message,
CoreFoundation services due timers before its normal stop and timeout checks.
The dispatch and Mach timer port paths remain active.

## Deadline fixture

`tests/appkit/RunLoopDeadlines.m` initializes AppKit and keeps a source in the
mode so a finite wait cannot succeed by returning from an empty mode. Its eight
cases cover a 30 ms NS deadline, two separate CF timers, a posted source, huge
and infinite runs stopped by a timer, an invalidated timer, and an NS timer.
Finite waits must take at least 20 ms and finish within 300 ms; the fixture also
checks callback counts and CF timeout/stop results. Elapsed time uses
`mach_absolute_time` with its timebase, because Darling's
`clock_gettime(CLOCK_MONOTONIC)` gave inconsistent results in the diagnostic
session.

Compile and run on macOS (Nushell syntax):

```nu
xcrun clang -arch x86_64 -mmacosx-version-min=10.15 tests/appkit/RunLoopDeadlines.m -framework Foundation -framework CoreFoundation -framework AppKit -o /tmp/RunLoopDeadlines-test
/tmp/RunLoopDeadlines-test
```

Run the same executable in the established Darling test prefix. A candidate
framework can be selected per process with `DYLD_FRAMEWORK_PATH`; this fixture
does not require Swift providers or a framework installation. Use the owned
virtual display when checking AppKit without interacting with desktop windows.

Observed native times were 35–40 ms for finite waits and 11–14 ms for stopped
runs. The reviewed fixture passed on the shared Darling daemon with finite waits
of 31–32 ms and stopped runs of about 11 ms. The original FrameLayout fixture
retaining its run-loop waits also passed geometry, pixels, hit testing, identity
and teardown checks against the candidate.

## Remaining dispatch and daemon limits

`tests/appkit/RunLoopDispatchTimers.m` preserves the extended diagnostic fixture,
including main-queue delivery and `dispatch_after`. It is a known failing gate:
a 10 ms dispatch timer callback was absent when a 30 ms CF run returned after
AppKit initialization and the preceding timer cases. This result is not a
passing dispatch-timer compatibility claim. Its native macOS run passed. A
minimal dispatch timer without AppKit passed on both the Darling baseline and
candidate; that narrower result does not establish AppKit timing parity.

Compile the diagnostic with `-fblocks` in addition to the flags above, substituting
its source and output names. Its abort on the missing callback is expected until
the dispatch issue is resolved.

The previous long-running daemon also delayed a plain 30 ms Mach receive by
4–30 seconds, independently of an NS/CF run-loop wait. The bounded CF receive
cannot guarantee timely return when the underlying Mach timeout is delayed.
The fresh isolated daemon returned that plain receive in 30 ms, and the current
shared daemon returned the NS deadline in about 33 ms. No Darling server change
is included here, and the cause of the previous daemon's delayed timers remains
unresolved.
