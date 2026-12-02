# Prepared root animation frames

CALayerContext prepares display callbacks, assigns texture IDs and performs the
existing Metal preparation before beginning a frame. It then captures one
media time, begins the renderer frame, draws that prepared tree at the same time,
and closes the frame in `@finally`. Its timer delegates to this same lifecycle
and presents the attached drawable after the frame ends.

Previously normal context rendering never began a frame. Animations created by
a display delegate kept beginTime 0, and the renderer evaluated uptime divided
by their quarter-second duration. Word726 demonstrated an evaluated scale of
−5.59e17 and effective tile dimensions around −3.42e20×−1.40e19. The old timer also
began before preparation, so callback-created animations missed that boundary.

The private `_darlingRenderPreparedLayerTreeAtTime:` method carries the captured
time into drawing without adding ivars or changing public class layout. The
existing private no-argument wrapper remains available. Public CARenderer
begin/render/end remains caller-owned; its prior current-clock drawing behavior
is preserved. This change does not implement a complete public custom-timeline
contract or change animation timing functions, repeat handling, or timer modes.

A newly started animation still begins at its authored `fromValue`; that first
frame may have zero geometry. A later frame must advance or expire it. No
common-mode timer workaround is included, and fixture success does not imply
that Word's event loop now services every animation timer.

## Owned regression

`tests/quartzcore-sdk/LayerAnimationFrames.m` is a Linux-built Objective-C SDK
fixture with private Darling context/renderer observations. Its dirty display
callback creates a child, attaches it, then sets animated bounds and position.
The unchanged baseline records display→legacy-draw without any begin/end and
fails with exit 21. The candidate records display→begin→draw→end, with identical
begin/draw timestamps and both animations starting at that timestamp.

A real 300ms delay lets the authored quarter-second animation expire. The next
timer frame draws red 255,0,0,255 into an actual GL framebuffer, with GL error 0.
The disabled-action control also draws red. Direct render and timer each own one
begin/end pair; public caller-driven rendering retains its own pair. A thrown
draw exception still ends its frame and propagates to the caller.

The prior managed X presentation gate also passes with this candidate: normal
backed display presents once, timer updates produce 512 blue X pixels, and
explicit offscreen drawing does not alter those visible pixels.

With the configured Linux Darwin toolchain from `docs/linux-darwin-swift-toolchain.md`,
compile from Nushell (POMLET_SWIFT_CLANG selects your compatible clang driver):

```nu
let sdk_version = (open $"($env.POMLET_DARWIN_SDK)/SDKSettings.json" | get Version)
^$env.POMLET_SWIFT_CLANG -target x86_64-apple-macosx14.0 -isysroot $env.POMLET_DARWIN_SDK -fblocks -fobjc-exceptions -Wno-deprecated-declarations $"-fuse-ld=($env.POMLET_DARWIN_LINKER)" $"-Wl,-platform_version,macos,14.0,($sdk_version)" tests/quartzcore-sdk/LayerAnimationFrames.m -framework Foundation -framework AppKit -framework QuartzCore -framework CoreGraphics -framework OpenGL -o /tmp/LayerAnimationFrames
```

Install that fixture at
`/private/var/pomlet-tests/layer-animation-frames/LayerAnimationFrames` in the owned
prefix, and put isolated candidate AppKit/QuartzCore frameworks with their
resource links under its `candidate` directory. Run without external markers:

```nu
podman exec pomlet-darling-baseline sh -lc 'DPREFIX=/prefix DARLING_NOOVERLAYFS=1 darling shell /usr/bin/env DISPLAY=:100 DYLD_FORCE_FLAT_NAMESPACE=1 DYLD_FRAMEWORK_PATH=/private/var/pomlet-tests/layer-animation-frames/candidate /private/var/pomlet-tests/layer-animation-frames/LayerAnimationFrames'
```

The GL-capable private display and framework provisioning are external
prerequisites. No fixture window is opened. The recorded direct launch needs no
unrelated compatibility insertion list. Selecting the unchanged `before`
framework directory reproduces the failure.
