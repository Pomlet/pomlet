# NSView clipping and visibility

An unclipped view forwards the incoming drawing region to its descendants.
Its `visibleRect` follows its parent or the window output rather than its layout
bounds. A clipping view intersects that region with its bounds. Detached,
unclipped roots report the native unbounded rectangle.

Painting outside a view does not expand its hit area. `hitTest` uses bounds after
coordinate conversion. Clipping toggles, window attachment and reparenting
invalidate cached visibility, including descendants. Clipping toggles also
invalidate the parent so old overflow coverage is repainted.

`VisibleRect.swift` compares native and Darling window visibility, clipping,
frame and bounds movement, hiding, resize, detachment and event bounds.
`OwnDrawRect.swift` verifies that an unclipped custom view receives the incoming
dirty rectangle and may paint beyond its own bounds.

`WindowPixels.swift --oracle` checks attached-window pixels on the native SDK.
Without `--oracle`, it creates a test window and reads phases from
`/private/var/pomlet-tests/window-clips/phase.txt`. Run it on an isolated X server,
then run `check-window-overflow.py` with `--display`, the host `--phase-file`
and fixture `--log` paths. `--x11-library` can identify a cached libX11 explicitly.
The driver checks exact pixel counts and rectangles through two unclipped
containers, clipping toggles, movement, old-coverage repainting and window resize.
The fixture exits after the driver writes `done`.

On a private container IPC namespace, disable MIT-SHM on the isolated Xvfb
server so software presentation does not attempt inaccessible shared memory.
This configures the test server; it does not modify desktop or application state.
