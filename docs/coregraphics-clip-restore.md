# Reusing realized clips during graphics-state restoration

`O2ContextRestoreGState` previously called `clipToState:` after every pop. The
builtin bitmap backend discarded its existing coverage and replayed every path
and image-mask phase, even when only paint or the CTM had changed.

The private `restoreClipToState:` hook defaults to replay. Only the builtin
backend opts into reuse. It compares the restored phase array's **ordered object
identities** with an immutable retained array from the last actual realization,
plus the realized antialias flag, antialiasing quality, interpolation quality,
and destination surface identity/dimensions. Matching inputs keep the existing
coverage and viewport. Changed inputs use the normal clip implementation.
No extra coverage images or SwiftUI render results are cached.

Phases have no mutators. Path phases copy their paths; image-mask phases retain
an image together with their fixed rectangle and device transform. A saved
clip-state copy retains these same phase objects in a different mutable array.
Comparison therefore checks phase identities rather than array identity or
geometric equality. A changed clip creates a new phase; resetting drops them.

The comparison uses the last realized inputs, not the outgoing gstate. Nested
restores may realize a phase list under different antialiasing before the caller
changes its flag back. Outgoing/restored flags can then match while the actual
coverage does not. The saved realization distinguishes that case.

Device clip reset, direct path/viewport changes, and every builtin
`setWidth:height:reallocateOnlyIfRequired:` call invalidate reuse. The resize
invalidation is unconditional even when the surface keeps its allocation or
returns without resizing. Mask realization failures do not publish a reusable
snapshot. Existing ivar offsets remain unchanged; new private fields are appended.
GDI, distill and other backends retain their existing replay behavior.

## Verification

`tests/coregraphics/ClipRestorePixels.m` is a genuine SDK pixel control on macOS
and Darling. It checks nonempty ink and untouched background, equal pixels after
unchanged restores, nested changed clips, a transformed image mask,
and the nested antialiasing history case. The Darling-only subclass additionally
counts actual replay calls, retains the existing coverage to prove identity,
and checks same-size resize invalidation and inside/outside clipping.

On canonical baseline `263013...`, eight unchanged restores caused eight
replays and the owned regression failed. The candidate causes zero path replays
and zero image-mask replays; coverage identity is preserved. Native SDK,
Darling SDK and owned controls pass, including changed/nested restores and
same-size resize. This proves the bounded bitmap workflow; it does not by itself
establish a Word startup speedup or visual improvement.

Build fixtures with the established Darwin compiler environment:

```nu
$env.POMLET_SWIFT_MODE = 'build-tests'
./tools/build-coregraphics-clip-tests /tmp/clip-tests
```

On macOS, `POMLET_SWIFT_MODE=verify` builds and runs only the genuine SDK control.
On Linux, `POMLET_ONYX_RUNTIME` can select the link input for private subclass
symbols. Run Linux-built fixtures separately in Darling, selecting the reviewed
candidate with `DYLD_FRAMEWORK_PATH`; this builder never deploys it.
