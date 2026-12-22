# Foundation system uptime

NSProcessInfo.systemUptime returns elapsed monotonic seconds using mach_absolute_time and mach_timebase_info. A failed timebase query or zero denominator returns zero. The public method signature and class layout remain unchanged.

The previous getter returned kern.boottime directly. That sysctl is a boot epoch: Darling's kernel wrapper subtracts Linux uptime from current wall time. It is not an elapsed duration. The runtime's Mach clock uses CLOCK_MONOTONIC nanoseconds and reports a 1:1 timebase.

`tools/build-system-uptime-test` builds a public SDK fixture that brackets three uptime reads with Mach clock samples. It checks finite nonnegative values, clock ordering and agreement within one microsecond of the bracket. It creates no application, window or event source.

The unchanged strict SDK fixture passes all three samples on native macOS. The previous Foundation failed with a boot epoch near 1.79 billion seconds against a Mach elapsed value near 249 thousand seconds; the corrected provider passes all three samples. The existing `tests/foundation-sdk/NotificationObserverLifetime.m` controls also pass. The separate CGEvent wrapper oracle could not create a private event source in a restricted native SSH account, so no wrapper clock parity is claimed.

This correction does not change AppKit event timestamps, keyboard factories or input routing. Those require independent evidence and changes.

The change preserves all exports, existing imports and dependencies; it adds a mach_timebase_info import through the existing libSystem dependency. The x86_64 NSProcessInfo ivar offsets and 48-byte class size are unchanged.
