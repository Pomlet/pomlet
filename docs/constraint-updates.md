# Active constraint updates

`tests/appkit/ConstraintUpdates.m` changes an active width constraint's constant
and a competing constraint's priority, then asks the parent to lay out without
explicitly marking any view dirty. It also checks that unchanged values and
inactive edits do not schedule layout. The window is never ordered onscreen.

Build with `tools/build-constraint-update-test`. With the native Darwin toolchain,
`POMLET_SWIFT_MODE=verify` also executes it; cross builds produce
`ConstraintUpdates-sdk-test` for execution in Darling.

Native macOS 26.3.1 and the updated Darling Foundation produce widths 100, 125,
then 200. The previous Darling Foundation retains width 100 after the constant
change and fails the assertion. Both Foundation architectures compile and link;
the runtime comparison uses x86_64.

Foundation now schedules layout when an active constraint changes. Its private
dynamic calls avoid a dependency on AppKit. It marks both the inferred owner and
its parent because the current parent layout reads children's dimension
constraints. Native AppKit tracks pending engine work separately and does not
expose the same dirty flags immediately after a changed value.

This fixes property-change invalidation. It does not fix descendant fitting,
inequality priorities, window size hints, or resize presentation.
