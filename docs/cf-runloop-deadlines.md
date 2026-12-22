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
`clock_gettime(CLOCK_MONOTONIC)` gave inconsistent results.

Compile and run on macOS (Nushell syntax):

```nu
xcrun clang -arch x86_64 -mmacosx-version-min=10.15 tests/appkit/RunLoopDeadlines.m -framework Foundation -framework CoreFoundation -framework AppKit -o RunLoopDeadlines-test
./RunLoopDeadlines-test
```

Run the same executable in a Darling test prefix. A rebuilt framework can be
selected per process with `DYLD_FRAMEWORK_PATH`; this fixture does not require
Swift providers or a framework installation. Use the private display
(`just private-display`) when checking AppKit without interacting with desktop
windows.

Native finite waits take 35–40 ms and stopped runs 11–14 ms; Darling measures
31–32 ms and about 11 ms. The FrameLayout fixture, which keeps its run-loop
waits, also passes geometry, pixels, hit testing, identity and teardown checks.

## Remaining dispatch and daemon limits

`tests/appkit/RunLoopDispatchTimers.m` preserves the extended diagnostic fixture,
including main-queue delivery and `dispatch_after`. It is a known failing gate:
a 10 ms dispatch timer callback was absent when a 30 ms CF run returned after
AppKit initialization and the preceding timer cases. This result is not a
passing dispatch-timer compatibility claim. It passes on native macOS. A
minimal dispatch timer without AppKit passes on Darling; that narrower result
does not establish AppKit timing parity.

Compile the diagnostic with `-fblocks` in addition to the flags above, substituting
its source and output names. Its abort on the missing callback is expected until
the dispatch issue is resolved.

A long-running darlingserver has been observed delaying a plain 30 ms Mach
receive by 4–30 seconds, independently of an NS/CF run-loop wait; a fresh daemon
returns it in 30 ms. The bounded CF receive cannot guarantee timely return when
the underlying Mach timeout is delayed. This fix does not change darlingserver,
and the cause of those delayed timers remains unresolved.
