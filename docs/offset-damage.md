# Offset layout damage

A native redraw trace found offset controllers requesting a full child
redraw on timeline updates. `NativeOffsetController.layoutContent` did so even
when both the child frame and bounds were unchanged.

It requests geometry damage only when those rectangles change. The parent
is also marked dirty on movement so the old position can be erased. Child content
updates keep ownership of their own display requests; this does not clear
existing damage or skip controller updates.

The shared public/owned `tests/swiftui-shared/OffsetEffect.swift` fixture includes an otherwise clean native
view. The old runtime fails an identical-offset update. The corrected runtime keeps the
child and its offset container clean, marks both on movement, and preserves
content-driven invalidation and view identity. Existing positive, negative and
zero offset controls pass as well.

The fixture also asserts parent damage on movement. Provider exports are
unchanged. This regression establishes damage behavior; it does not prove that
active animations become idle or that resize black frames are fixed.

The same trace shows each child focus reconstructing all ancestor mask clips;
see [immutable snapshot clipping](immutable-clip-snapshots.md) for the clip reuse
that followed.
