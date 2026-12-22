# Installed stack constraints

NSStackView updates install ordinary binary constraints and private affine
constraints for shared distribution variables. Fitting reads these installed
rows through the existing layout model. Stack hugging and clipping priorities
have separate per-axis storage; the native default hugging priority is the float
immediately below 250.

An update builds and validates its replacement rows before installation. Unchanged live
rows retain their identities. New rows are installed before obsolete generated
rows are removed; a failed installation removes its new rows and leaves the
stack pending. Authored constraints are outside the generated ledger.

The public SDK fixture in `tests/appkit/StackGeneratedConstraints.m` checks 90
distribution/grouping/child-priority cases and 22 controls for vertical stacks,
a recorded real-application stack configuration, hidden members, zero-spacing Fill containers, and stack-specific
priorities. The same source runs against native AppKit and Darling. Checks cover
fitting sizes, observable row counts, intrinsic wrappers and query purity. The
custom-priority controls also inspect row families, relations and priorities.
Its private branch checks row identity, authored-row preservation and rollback.
Run it with `just test StackGeneratedConstraints`.

Required hugging on both axes changes the Gravity row topology: cross edges
become required equalities, alignment and containment rows disappear, and gaps
become required equalities without priority decrements. Optional clipping keeps
separate terminal containment and preference inequalities. Hidden members keep
their intrinsic dimensions and receive two origin relations at priority 250.
Zero or one visible Fill member has no spacing restriction because it has no gap.

Unsupported configurations raise before installing a replacement: RTL, unproven
alignments and non-Gravity group/count combinations, nondefault gap spacing
outside Gravity, custom priorities outside Gravity, priority zero requiring physical
detachment, physically detached members, and invalid proportional intrinsic weights.
Optional visibility priorities use ordinary rows when space is available; automatic
detachment under space pressure remains unimplemented.

This change preserves the existing manual frame layout. The shared solver frame
traversal is a separate integration; fitting tests do not prove rendering,
resizing or input. In the combined experimental traversal, Fill allocation still
differs from native.
