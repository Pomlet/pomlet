# Resize presentation oracle

`tests/appkit/ResizePresentationOracle.m` is a public AppKit caller compiled
against the provisioned macOS SDK. Build it with the existing interactive fixture
builder:

```nu
tools/build-appkit-layer-visibility-tests /tmp/pomlet-resize-fixtures
```

Run `ResizePresentationOracle-sdk-test COMMAND_FILE` with the selected Darling
providers. The command file must exist. Append `resize`, `redraw`, or `quit`, each
followed by a newline. The fixture never requests key/main window status. Keep its
`PomletResizeOracle` window on the test workspace using the host window rule.

The initial content is 681 by 480; `resize` requests 1516 by 966. In this backend,
the corresponding native windows measured 681 by 503 and 1516 by 989. Vertical
red, green, and blue bands cover the content width. A yellow strip is at the top
and a magenta strip at the bottom. These check width, channel order, and vertical
orientation independently. Validate captured native pixels as well as draw logs;
a successful draw callback alone does not prove presentation.

## Experiment 824

An isolated X11 backend sent the existing Onyx bitmap through `XPutImage` instead
of EGL. It checked bitmap/visual format and borrowed-buffer ownership, and kept
the prior OpenGL route as a fallback. It rebuilt only X11Window.m. Both x86_64 and
i386 builds retained the export names and linked library dependencies. Three
independent oracle runs showed complete bands and correctly oriented strips at
250 milliseconds and one second after observing the resized draw log. A preceding
private checkpoint experiment also held the renderer after its first direct
presentation; those instrumented builds are separate from the production trial.

The real Word check contradicted treating this as a resize fix. Four alternating
width changes produced 111 paired native strip captures in 12.98 seconds. Both
windows had transient fully black sampled strips, and the popup also had uniform
nonblack intervals. Word consumed 11.82 CPU seconds during that observation.
Strip sampling does not prove that every other pixel or intervening frame was
correct. The backend experiment was removed from the worktree and runtime.

A subsequent bounded, read-only debugger observation captured a popup bitmap
of 464 by 966 with **every byte representing opaque gray (`edededff`)** before
`X11Window.flushBuffer`. Its 511-view hierarchy was present; the root and 508 other views were marked
clean, while two descendants remained dirty.
Later flushes contained colored pixels. Earlier resize Expose flushes had no CPU
context at all. These establish a missing-bitmap interval and an actual blank
CPU draw, in addition to earlier independent evidence of delayed EGL presentation.
They do not yet identify which view, mask, clip, or display traversal causes the
blank draw. Do not replace it with a blanket extra swap or claim that a presentation
backend change fixes the rendering defect.

Reproduction artifacts, pixel records, raw frame chains, source patch, ABI review,
and build logs are in `/tmp/pomlet-session-presentation824`. These scratch artifacts
are local evidence, not installed build inputs. The Word goal remains incomplete:
resize stability, responsiveness, editing, saving, and reopening still need real
workflow verification.

## Retaining existing pixels during resize

X11Window now requests `NorthWestGravity` when creating its native window. The
server can retain overlapping pixels at the top-left during a size change while
AppKit computes and draws the new layout. There is no client bitmap copy. Newly
exposed areas still need painting, shrinking discards pixels outside the new
bounds, and X servers may decline the gravity request.

Append `resize-delayed` to the oracle's command file to pause for 1.5 seconds
before its first resized draw. The flushed `ORACLE pending phase=resized` and
`ORACLE resume phase=resized` markers delimit that interval. During it, inspect
native pixels, rather than treating a draw log as presentation evidence.

A baseline/candidate Xwayland test resized the oracle from 681×503 to 1516×989.
At 150 milliseconds into the pending interval, the baseline's sampled row was
black. The candidate retained its original red, green, and blue bands over the
old 681-pixel overlap. Newly exposed pixels remained unpainted. Both providers
still exhibited the existing delayed/stale EGL presentation after drawing in the
hidden workspace; retaining pixels does not repair that separate problem.

A same-process Word 16.113.4 comparison changed only the native gravity attribute.
Four alternating width changes produced 16 wholly black popup strip samples and
three document samples in the 114-sample control. None of the 111 candidate
samples were wholly black. Word CPU time was 12.92 versus 13.02 seconds over about
13 seconds, with the comparison section scrolled into view. These are sampled
strips, not proof about every pixel or intervening frame.

The rebuilt backend was then used for a fresh Word launch. Both mapped windows
reported gravity 1 without runtime modification. Another four-resize run sampled
113 pairs of strips over 13.05 seconds, used 4.95 Word CPU seconds, and had no
wholly black samples. Partially black regions remained. The lower CPU figure is
from the initial popup section and is not a comparison-section speedup.

The earlier opaque gray CPU overwrite has a separate verified correction in
[AppKit layer updates](appkit-update-layer.md). Whole-app resize stability,
layout, input coverage, editing, save, and reopen remain incomplete. Native pixel
captures, geometry, gravity readback, and logs are in
`/tmp/pomlet-session-input830/gravity-build`.

## Distinguishing drawing from a blocked flush

The oracle emits `ORACLE_TIME` records around resize requests, painting, and
`flushWindow`. `wall` uses `CLOCK_MONOTONIC_RAW`; `cpu` is process user plus system
time from `getrusage`, including worker threads. Check `clock_status=0,0` before
subtracting timestamps. Painting starts after the intentional delayed-resize
pause, which is separately marked. Logging covers the first 32 draws and the
first 16 flushes in each initial/resized phase. A `flush-after` record establishes return from AppKit's
flush, not compositor presentation; native pixel captures are still required.

In experiment 831, the canonical backend painted the resized bands in about
6–7 ms. Its worst recorded flush took 1,657 ms wall time and 3.66 ms process CPU.
The old 681-pixel presentation remained visible in early captures before the full
1,516-pixel bands appeared later. A private bitmap-context swap-interval-0
candidate reduced the worst recorded flush to 16 ms and displayed the full bands
in the first completed-draw capture. Native CGL contexts defaulted to interval 1
in the separate Mac probe; this candidate deliberately changes the private bitmap
presentation policy. Application-created contexts keep their existing policy.

The Word trial paints the enlarged area, but still has partial black regions and
incorrect layout. A subsequent comparison kept the same live Word UI and geometry
while changing its private swap interval from 1 to 0 and back to 1. Eight-second
CPU samples measured 30%, 95%, and 27% of one core, respectively. The always-0
candidate was rejected and its production source change removed. The runtime
control was restored to interval 1. The oracle result does not establish whole-app
resize completion. Candidate source, timing logs, and native pixel records are in
`/tmp/pomlet-session-input831`.

Querying EGL surface dimensions before binding was also tested. A longer control
showed both that candidate and the baseline eventually presenting the same bands;
the apparent improvement in an instrumented run was timing dependent. That query
change was not adopted.

## Expose redraw ordering

The X11 Expose handler previously uploaded its existing bitmap before notifying
the NSWindow delegate of the damaged region. That delegate schedules painting;
the normal AppKit display pass subsequently flushes the painted bitmap. The
handler now sends damage notification without the earlier upload. Swap pacing
remains at its existing setting, and no extra swap or bitmap copy is introduced.

Two fresh oracle runs retained the old overlap during the intentional delay and
showed full-width red/green/blue samples in the first completed-draw capture.
Their worst recorded flushes were 60 ms and 13 ms, compared with 1,657 ms in the
earlier control. These are observations in a hidden workspace, not bounds on
latency or proof about every pixel.

A fresh Word 16.113.4 launch used the rebuilt backend. Four alternating width
changes produced 111 paired native strip captures over 13.07 seconds, using
5.03 Word CPU seconds. No sampled strip was wholly black. Partial black regions
remained, as did incorrect layout. A separate three-second idle sample used about
34% of one CPU core, rather than the 95% observed with the rejected interval-0
policy. These measurements do not establish that all input, editing, saving, or
resize rendering works.

Source, build logs, native pixel records, and timing data are in
`/tmp/pomlet-session-input831/expose-no-prepaint` and
`/tmp/pomlet-session-input832`.
