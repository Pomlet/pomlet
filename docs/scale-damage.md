# Scale geometry damage

`NativeScaleController` previously invalidated its child on every update,
including identical positive and negative scales. It now requests geometry
damage only when its surface or child geometry, mirror state, or visibility
changes. Its container is also invalidated to erase the old position. Existing
content-driven damage remains set when the geometry is unchanged.

The shared `ScaleDamage` SDK fixture fails against the previous runtime on its
first identical-scale update. The same binary passes against the candidate,
covering stable positive/negative scales, movement, mirroring, content changes,
hide/show, view identity and a host resize. The offline Debug provider build
recompiled `Animation.swift` using the existing SwiftPM cache. Its exported
symbols are unchanged.

Word 16.113.4 loads the candidate from `/private/var/pomlet-tests/scale-damage819`.
A targeted document width change also resized its tiled popup. In the candidate
run, the popup was uniform at the first capture, 2.48 seconds after the request;
it contained content at 4.47 seconds. Word used 8.55 CPU seconds during the
8.63-second observation. The baseline also used nearly a full core. These runs
do not establish a sustained Word performance improvement or a black-frame fix.
Both runs restored the document width and left windows in `pomlet`.

Build, regression and live measurement evidence:
`/tmp/pomlet-session-scale-damage819`. Runtime SHA256:
`e016d50b68c1ac467617ec8e4713211a5da4b05ae9f3779c25043b5be704c97e`.
