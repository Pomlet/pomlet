# Unchanged frame assignments

The low-level frame mutator returns for identical rectangles before invalidating a rendered ancestor. Public setFrame still dispatches setFrameOrigin and setFrameSize, including unchanged values, so subclass callback order is preserved. Actual geometry changes still invalidate the previous paint footprint before mutating geometry.

The Darling rendered-subtree mode of `tests/appkit/FrameDamage.m` checks unchanged frame, origin, size and rendered-group assignments leave child, group and root clean with zero ancestor invalidations. It then moves and resizes a child inside a fixed rendered group. Damage covers that group's existing paint footprint; incremental pixels match a fresh full raster, the old red child location clears, and the new location paints. This does not prove new-location damage when moving the rendered group itself or changing its shadow outsets.

Without the early return, the first unchanged assignment leaves root/group dirty with four ancestor invalidations. The corrected provider passes all no-op and child pixel checks. A separate native mode uses ordinary NSView ancestors, without private rendered-subtree hooks, and confirms unchanged geometry does not dirty them. The same native SDK binary is used for both modes. Existing frame-setter dispatch and exception-recovery regressions also pass.

Both architectures keep all exported names and flags, imports and dependencies. All 58 x86_64 NSView ivar offsets and its class_ro instance size 555 remain unchanged; legacy i386 has no corresponding modern ivar metadata to compare.
