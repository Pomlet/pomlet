# Resize presentation oracle

`tests/appkit/ResizePresentationOracle.m` is a public AppKit caller compiled
against the provisioned macOS SDK. Build it with the existing interactive fixture
builder:

```nu
tools/build-appkit-layer-visibility-tests OUTPUT_DIRECTORY
```

Run `ResizePresentationOracle-sdk-test COMMAND_FILE` with the selected Darling
providers. The command file must exist. Append `resize`, `resize-delayed`,
`redraw`, or `quit`, each followed by a newline. The fixture never requests
key/main window status. Keep its `PomletResizeOracle` window on the test
workspace using the host window rule.

The initial content is 681 by 480; `resize` requests 1516 by 966. In this backend,
the corresponding native windows measure 681 by 503 and 1516 by 989. Vertical
red, green, and blue bands cover the content width. A yellow strip is at the top
and a magenta strip at the bottom. These check width, channel order, and vertical
orientation independently. Validate captured native pixels as well as draw logs;
a successful draw callback alone does not prove presentation.

## Rejected XPutImage presentation

Sending the Onyx bitmap through `XPutImage` instead of EGL showed complete,
correctly oriented bands in the oracle, but application resizes still showed
transient fully black and uniform nonblack intervals. It was not adopted.

A read-only debugger observation captured a popup bitmap whose every byte was
opaque gray (`edededff`) before `X11Window.flushBuffer`, with the root and most
views marked clean. Later flushes contained colored pixels; earlier resize
Expose flushes had no CPU context at all. This established a missing-bitmap
interval and an actual blank CPU draw, separate from delayed EGL presentation.
Do not replace it with a blanket extra swap or claim that a presentation backend
change fixes a rendering defect. The gray CPU overwrite has a separate
correction in [AppKit layer updates](appkit-update-layer.md).

## Retaining existing pixels during resize

X11Window requests `NorthWestGravity` when creating its native window. The
server can retain overlapping pixels at the top-left during a size change while
AppKit computes and draws the new layout. There is no client bitmap copy. Newly
exposed areas still need painting, shrinking discards pixels outside the new
bounds, and X servers may decline the gravity request.

Append `resize-delayed` to the oracle's command file to pause for 1.5 seconds
before its first resized draw. The flushed `ORACLE pending phase=resized` and
`ORACLE resume phase=resized` markers delimit that interval. During it, inspect
native pixels, rather than treating a draw log as presentation evidence.

On Xwayland, resizing the oracle from 681×503 to 1516×989 without the gravity
attribute shows a black sampled row 150 milliseconds into the pending interval.
With it, the original red, green, and blue bands remain over the old 681-pixel
overlap; newly exposed pixels remain unpainted. In application resize sampling,
the gravity attribute eliminated wholly black strip samples without changing CPU
time. Partially black regions can remain.

## Distinguishing drawing from a blocked flush

The oracle emits `ORACLE_TIME` records around resize requests, painting, and
`flushWindow`. `wall` uses `CLOCK_MONOTONIC_RAW`; `cpu` is process user plus system
time from `getrusage`, including worker threads. Check `clock_status=0,0` before
subtracting timestamps. Painting starts after the intentional delayed-resize
pause, which is separately marked. Logging covers the first 32 draws and the
first 16 flushes in each initial/resized phase. A `flush-after` record establishes return from AppKit's
flush, not compositor presentation; native pixel captures are still required.

With the earlier Expose handling, the backend painted the resized bands in about
6–7 ms, but its worst flush took 1,657 ms wall time and 3.66 ms process CPU, and
the old 681-pixel presentation stayed visible before the full bands appeared.

A swap interval of 0 for the private bitmap context reduced the worst flush to
16 ms, but tripled idle CPU use in a live application (about 95% of one core
versus 30% at interval 1). It was rejected; the bitmap context keeps interval 1,
matching the native CGL default, and application-created contexts keep their own
policy. Querying EGL surface dimensions before binding was also tested; a longer
control showed no difference from the previous behavior, so it was not adopted.

## Expose redraw ordering

The X11 Expose handler previously uploaded its existing bitmap before notifying
the NSWindow delegate of the damaged region. That delegate schedules painting;
the normal AppKit display pass subsequently flushes the painted bitmap. The
handler sends damage notification without the earlier upload. Swap pacing
remains at its existing setting, and no extra swap or bitmap copy is introduced.

Oracle runs with this ordering retain the old overlap during the intentional
delay and show full-width red/green/blue samples in the first completed-draw
capture. Worst recorded flushes were 60 ms and 13 ms, compared with 1,657 ms
before. These are observations in a hidden workspace, not bounds on latency or
proof about every pixel. Partial black regions and incorrect layout can remain
in larger applications.
