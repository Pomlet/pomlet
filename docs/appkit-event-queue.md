# AppKit masked event selection

`NSDisplay.nextEventMatchingMask:untilDate:inMode:dequeue:` searches the queue
in FIFO order for the first matching event. Unmatched events remain queued.
A peek retains every entry; a dequeue removes only the selected entry. The
existing run-loop wait, deadline handling and internal `NSAppKitSystem` fallback
remain unchanged. `discardEventsMatchingMask:beforeEvent:` is outside this fix.

Build the public SDK control with `tools/build-appkit-event-queue-tests OUTPUT_DIRECTORY`,
using the existing Darwin build helper configuration. `tests/appkit/EventQueue.m`
posts only process-owned key and mouse events and creates no windows. It checks
that a failed masked poll retains a key, repeated peeks return that same key,
and selecting a mouse event behind a key preserves FIFO order for later key
and mouse dequeues.

Native macOS passes the fixture. A Darling AppKit that drops unmatched events
fails its first key-retention assertion after the unmatched poll; the corrected
provider passes, retaining unmatched events and preserving peek/FIFO behavior.
Both Mach-O slices preserve all previous export names and flags. The i386 slice
is compiled but not behaviorally tested. A private AppKit under test needs a
complete AppKit.framework resource layout selected with `DYLD_FRAMEWORK_PATH`
so the window-server bundle resources can be discovered; do not also insert a
duplicate AppKit image.
