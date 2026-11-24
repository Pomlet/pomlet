# Foundation system uptime

NSProcessInfo.systemUptime returns elapsed monotonic seconds using mach_absolute_time and mach_timebase_info. A failed timebase query or zero denominator returns zero. The public method signature and class layout remain unchanged.

The previous getter returned kern.boottime directly. That sysctl is a boot epoch: Darling's kernel wrapper subtracts Linux uptime from current wall time. It is not an elapsed duration. The runtime's Mach clock uses CLOCK_MONOTONIC nanoseconds and reports a 1:1 timebase.

`tools/build-system-uptime-test` builds a public SDK fixture that brackets three uptime reads with Mach clock samples. It checks finite nonnegative values, clock ordering and agreement within one microsecond of the bracket. It creates no application, window or event source.

The unchanged strict SDK fixture passed all three samples on native macOS. Canonical Foundation dd72827deeaa failed with a boot epoch near 1.79 billion seconds against a Mach elapsed value near 249 thousand seconds. Private candidate 80cbe24a5400 passed all three strict samples; its loaded framework path was recorded. Existing NotificationObserverLifetime SDK controls also passed with the candidate. The separate CGEvent wrapper oracle could not create a private source in the restricted native SSH account; no wrapper clock parity is claimed.

This correction does not change AppKit event timestamps, keyboard factories or Word input routing. Those require independent evidence and changes.

The cached baseline relink is byte-exact dd72827deeaa. Of 236 resolved object inputs, 235 are unchanged; only NSProcessInfo.m.o is replaced. Both slices preserve all export names and flags and existing import names/flags. Each adds the expected mach_timebase_info import through the existing libSystem dependency; dependencies remain unchanged. All five x86_64 NSProcessInfo ivar offsets and its 48-byte class size are unchanged. The legacy i386 slice has no modern class/ivar metadata to inspect. These are isolated candidate gates; no deployment is claimed.
