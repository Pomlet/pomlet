# AppKit queued-event wake

Darling's X11 polling timer can enqueue input while `nextEventMatchingMask:` is waiting indefinitely in `CFRunLoopRunInMode(..., true)`. A timer callback does not count as a handled input source, so the wait can remain blocked after the event arrives.

The X11 backend owns a version0 run-loop source. Posting an NSEvent signals this source and wakes the main loop; handling it returns the event wait without executing application callbacks. The existing polling timer and its cadence remain unchanged. For an explicitly requested run-loop mode, the backend temporarily registers the source and timer only when missing, then removes only its own registrations. The source has no retained callback object and is invalidated before the timer during display teardown.

Build the public SDK control with `tools/build-appkit-event-wake-tests OUTPUT_DIRECTORY`, using the existing Darwin build helper configuration. Native verification creates a deferred, unshown window and posts owned keys from main-loop timers. It checks delayed default/custom-mode waits, repeated draining, nested same/different-mode waits, and a finite empty poll. A five-second watchdog bounds a broken indefinite wait. Native AppKit passes; the previous Darling X11 backend times out. The candidate passes the same SDK control, including the backend-specific resource checks, both with the existing AppKit runtime and with the independent frame-dispatch candidate.

Run `EventWake-sdk-test --darling-owned` against the candidate backend to additionally check temporary registration cleanup and source/timer invalidation after releasing a separately allocated display. Do not run this backend-specific branch on macOS.

Production verification preserves all old ivar offsets and export flags: x86_64 X11Display instance size grows from 128 to 136 bytes with the source appended at offset 128; all 61 existing exports remain. The i386 slice retains its 8 exports and has no class/ivar records in either baseline or candidate. Exact baseline relinking reproduced the installed backend; only X11Display.m.o changed among seven cached objects.

This change preserves existing queue selection behavior. Native AppKit separately preserves unmatched queued events; that contract needs an independent queue fix. A successful wake also does not establish that an inactive application accepts editing or saves a document.

The owned public SDK tests demonstrate event-wait wake behavior. Actual Word event dispatch and editing remain a separate workflow gate.
