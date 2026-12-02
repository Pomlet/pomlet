# Blocking modal sessions

`runModalForWindow:` used to repeatedly call the public, nonblocking
`runModalSession:` without waiting for a source or timer. Even an idle modal
therefore repeatedly displayed windows and consumed a CPU core in Word.

The private blocking loop now waits in `NSModalPanelRunLoopMode` after draining
events. It uses the next genuine timer deadline, or distant future when no timer
is scheduled. Public `runModalSession:` remains nonblocking. No polling interval
is introduced.

Stopping a modal also stops the active main run-loop wait. Off-main stop requests
retain the intended session and schedule a main-thread performer in the modal
and default modes. Stack insertion, removal and capture share synchronization.
Requests for ended sessions are ignored; a request captured for an outer session
does not stop a newer nested session.

## Verification

`tests/appkit/ModalIdleSDK.m` is an ordinary macOS SDK client. It exercises timer
stop, timer abort, posted event wake, an off-main stop queued before entering the
wait, absent/ended/nested session identity, and nonblocking public session calls.
The original busy loop failed its bounded-pass assertion (2,715 calls in 750 ms).
The candidate passes all checks after the server wait-to-suspend correction.
Its three timer cases make 21, 24 and 23 session calls in approximately 755 ms
each, with 101, 51 and 54 ms process CPU respectively in the recorded run.

Earlier bounded runs against the stalled old daemon could not deliver timers.
One later run was also terminated before completing nested-session checks. Those
are not passing evidence. The unchanged complete run exits successfully against
the current daemon; the instrumented run independently completes the same checks.
Evidence is under `/tmp/pomlet-session-suspend-handoff813`, with SDK logs inside
the owned prefix at `/private/var/pomlet-tests/modal-idle810/original-final813.log`.

This addresses idle modal scheduling. Black frame presentation, slow drawing,
and usable Word editing require separate real application verification.

Word 16.113.4 launches with this private AppKit candidate in `pomlet`. Its popup
can produce content, but the process still consumes approximately one CPU core.
A bounded read-only main-thread stack snapshot finds text measurement and
scheduled child drawing. The SDK idle improvement therefore does not establish
a Word CPU improvement; active or repeated rendering remains to investigate.
