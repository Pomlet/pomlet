# X11 child frame retention

X11 layer subwindows request `NorthWestGravity`, matching top-level windows.
Resizing retains the common old top-left pixels while the next frame is being
computed. Newly exposed pixels still require a new draw. This changes no swap
interval, frame scheduling, GL synchronization or application event policy.

`tools/build-x11-size-hints-tests OUTPUT_DIRECTORY` builds
`X11ChildRetention-owned-test` alongside the existing backend component tests.
This is a Darling-owned backend caller: `platformWindow`,
`createSubWindowWithFrame:` and the CGL native-window helpers are private
compatibility APIs. It is not a native AppKit verification fixture. Its GL
commands paint RGB regions; it adds no GL read/query/finish instrumentation.

The fixture takes one private command-file path. An existing launcher must pass
that path, select the intended provider and redirect stderr to a private log.
`tests/appkit/child_frame_retention.py` receives the corresponding host paths
with `--commands`, `--fixture-log`, `--evidence-dir`, and a launcher command after
`--`. `--display`, `--x11-library` and `--composite-library` can select an existing
X server and libraries. The script does not install packages or start X servers.
Before launching on the desktop, the caller must route the unique
`PomletChildRetentionOracle` title to the test workspace without activation.
No floating/tiling or workspace transitions are performed by the fixture.

The protocol creates a real backend child and CGL drawable, presents an RGB
frame, grows it from 240x180 to 400x240, then shrinks it to 180x120. During each
resize the next paint is withheld until three host captures complete. XComposite
reads the parent pixmap where the native child is drawn: 35 old-area points on
grow and 20 on shrink must exactly match the preceding frame. The test also
checks the actual child's `bit_gravity`. It sends `quit` in its cleanup path.
The launcher must impose its own bounded
watchdog for a fixture stuck inside a blocking driver call. A shutdown timeout
still closes the host X connection and saves evidence, propagates failure, and
records `shutdown_timeout`/`launcher_still_running`; it does not claim that an
unresponsive remote/container child exited.
Use `--expect-discard` only to establish the old backend's failure: gravity zero
and black old-area points during both delayed-paint intervals.

The controlled baseline discarded all sampled old pixels; the candidate retained
all of them in all three captures per size. This is runtime proof for actual
backend GL children. It does not establish that every Word resize is correct:
Word also has independent contexts, new-area painting and application layout.
