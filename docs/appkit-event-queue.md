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

Native macOS passes the unchanged fixture. The previous Darling AppKit
fails its first key-retention assertion after the unmatched poll. This contract
fix does not by itself establish that Word accepts editing or that every wheel
event reaches its document view.

The cached candidate rebuild changes only NSDisplay.m.o;334 other AppKit objects
remain byte-for-byte unchanged. Both Mach-O slices preserve all previous export
names and flags (3498 x86_64,1536 i386). The newly built managed public SDK
fixture passes with candidate8389ea80, retaining unmatched events and preserving
peek/FIFO behavior. The i386 slice is compiled but not behaviorally tested. The
first private-dylib test could not discover the window-server bundle resources;
the successful gate uses a complete owned AppKit.framework resource layout and
DYLD_FRAMEWORK_PATH, with no duplicate inserted AppKit image. Real Word remains
the subsequent application gate; no editing/save/reopen claim follows from this
queue fixture.
