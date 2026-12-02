# Curved fill tessellation

Onyx fills fresh paths by subdividing curves in device coordinates. Both internal
control points must be within 1/256 pixel of the finite endpoint segment before
emitting a line. Subdivision stops at depth eight, bounding each curve at the
previous implementation's 256 segments. Large curves reaching that cap retain
only the previous sampling density, rather than an unconditional error guarantee.

The fill walker closes open subpaths and supports quadratic and cubic curves.
It skips stroke tangents, dash lengths, and intermediate vertex storage. Existing
stroke and path-query tessellation remains unchanged. Query/stroke-warmed vertex
caches retain their existing fill route. Nonfinite or extreme transformed geometry
falls back before emitting adaptive edges. Fresh reused VGPath objects without a
vertex cache recompute subdivision on each fill.

## Verification

Build the public SDK fixture with `tools/build-coregraphics-curve-tests OUTPUT`.
`CurvedFill-sdk-test` checks 24 dense-reference pixel cases and eight lifecycle
controls, including loops, cusps, collinear reversal, implicit closes, even-odd
holes, quadratic curves, affine transforms, combined fill/stroke, large geometry,
and empty paths. Native macOS 26.3.1 and Darling pass. Six dashed-stroke bitmap
checksums match the previous Darling provider exactly. Six existing clipping and
mask regressions also pass with the new provider.

Pixel identity is not claimed. Against a 4096-segment polygon reference, the new
Darling fixture has maximum channel error 8/255 and worst integrated alpha error
0.116%; the previous provider measured 4/255 and 0.011%. Native CoreGraphics curve
and polygon antialiasing differ more, especially on tiny shapes. The fixture checks
both image-wide error and foreground-relative error.

For optional CPU timing, run `CurvedFill-sdk-test --benchmark 1000`. An isolated
Debug provider comparison measured 1.485 to 0.340 CPU seconds for reused CGPath
fills, and 1.466 to 0.297 seconds when rebuilding the CGPath. These 4.4–4.9x
results concern the tested fill calls, not the whole application.

Word 16.113.4 runs with the candidate. A four-resize check sampled 111 pairs of
window strips over 13.12 seconds and consumed 4.89 Word CPU seconds. Transient black
strips persisted; layout, responsiveness, input, editing, save, and reopen still
require real workflow verification. Do not treat this optimization as a complete
resize repair. Evidence is in `/tmp/pomlet-session-layer-render829`.
