# Blocking modal sessions

`runModalForWindow:` used to repeatedly call the public, nonblocking
`runModalSession:` without waiting for a source or timer. Even an idle modal
therefore repeatedly displayed windows and consumed a full CPU core.

The private blocking loop waits in `NSModalPanelRunLoopMode` after draining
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
The previous busy loop failed its bounded-pass assertion (2,715 calls in 750 ms).
The blocking loop passes all checks; it depends on the server wait-to-suspend
correction for timer delivery. Its three timer cases make about two dozen session
calls in approximately 755 ms each.

This addresses idle modal scheduling only. Black frame presentation, slow
drawing and CPU use from active or repeated rendering are separate problems.
