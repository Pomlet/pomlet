# Present completed attached layer timer frames

A CALayerContext timer renders one root frame between `beginFrameAtTime:` and
`endFrame`. When that context has an attached subwindow, it now flushes the
drawable after `endFrame`. Rendering already makes the context current before
issuing the GL commands, so the flush presents that completed root frame.
Unattached contexts do not implicitly present, and direct `render` retains its
existing offscreen/FBO behavior.

Normal NSView display needs no change. The actual backing bitmap graphics
context reports `isDrawingToScreen == YES` in Darling, and its existing display
path already renders and flushes once for its owning context. Layered children
borrow that context and do not cause additional descendant flushes. Explicit
`displayRectIgnoringOpacity:inContext:` remains an offscreen path and does not
present a layer frame.

The owned fixture uses public NSView display and CALayer animation APIs; it never
requests a flush. Method observers count framework flush/timer calls. On a
private Xvfb sharing the actual Darling application's IPC namespace, unchanged
baseline display produces exactly 256 red and 256 green pixels, but timer-only
contents updates leave those stale pixels visible and produce zero flushes.
The candidate presents exactly 512 blue pixels from that update. Each completed
attached timer frame flushes once (22 frames/22 flushes in the recorded run).

Drawing subsequently into an explicit bitmap produces both red/green regions
without replacing the onscreen blue contents or flushing. An unattached context
timer also performs no flush. These gates preserve the offscreen rendering path;
they do not claim to test the complete NSPrintOperation subsystem.

The genuine SDK Objective-C fixture is `tests/appkit/LayerFramePresentation.m`.
It contains private runtime observations for the owned Darling implementation.
The accompanying X capture/orchestration scripts record the actual drawable
pixels and require one mapped root drawable. Use a private X server that shares
Darling launchd/application IPC, or disable its MIT-SHM extension. The separate
host-X-server IPC mismatch is not fixed by this source change. No user display
windows are moved or focused.

## Run the owned X gate

Install the Linux-built fixture as
`/private/var/pomlet-tests/layer-frame-presentation/FramePresentation` in the
Darling prefix. Put the isolated AppKit/QuartzCore frameworks, including their
required resource links, under its `candidate` directory. Start the private
24-bit X server on `:100` in the actual Darling application's IPC namespace;
a host X server with MIT-SHM disabled also works. The runner does not provision
frameworks, build the fixture, or start an X server.

From the repository, run this Nushell command against the existing owned
`pomlet-darling-baseline` container:

```nu
let prefix = (podman volume inspect pomlet-darling-prefix | from json | get 0.Mountpoint)
python3 tests/appkit/layer_frame_presentation.py --prefix $prefix --display :100 --evidence-dir /tmp/pomlet-frame-evidence -- podman exec pomlet-darling-baseline sh -lc 'DPREFIX=/prefix DARLING_NOOVERLAYFS=1 darling shell /usr/bin/env DISPLAY=:100 DYLD_FORCE_FLAT_NAMESPACE=1 DYLD_FRAMEWORK_PATH=/private/var/pomlet-tests/layer-frame-presentation/candidate /private/var/pomlet-tests/layer-frame-presentation/FramePresentation'
```

If libX11 is unavailable to Python's normal library lookup, add
`--x11-library /path/to/libX11.so.6`. Prefix, display, evidence directory and the
trailing fixture command are parameters. An existing launcher that redirects
output can be supplied with `--fixture-log /host/path/to/its/log`.

For the unchanged baseline, use `--expect-stale` and change the isolated
framework directory from `candidate` to `before`. The runner then requires stale
red/green pixels, zero timer flushes and fixture exit 21. Candidate mode requires
blue pixels, preserved offscreen output, one presentation per timer frame and
fixture exit 0. It writes three X pixel reports and the fixture log, then removes
its own synchronization markers. It uses no fixture-requested render or flush.
