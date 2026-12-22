# Scale geometry damage

`NativeScaleController` previously invalidated its child on every update,
including identical positive and negative scales. It requests geometry
damage only when its surface or child geometry, mirror state, or visibility
changes. Its container is also invalidated to erase the old position. Existing
content-driven damage remains set when the geometry is unchanged.

The shared `tests/swiftui-shared/ScaleDamage.swift` SDK fixture fails against
the previous runtime on its first identical-scale update. The same binary passes
against the corrected runtime, covering stable positive/negative scales,
movement, mirroring, content changes, hide/show, view identity and a host
resize. Exported symbols are unchanged. This does not establish a sustained
performance improvement or a black-frame fix during resize.
