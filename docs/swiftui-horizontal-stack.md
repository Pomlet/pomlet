# Horizontal stack hosting

HStack flattens tuple, group, optional and identified collection children into
retained mounts in the same collection controller used by vertical stacks and
grids. Its distinct horizontal layout policy measures current content at zero
and infinite width to rank flexibility, then distributes a finite width in that
order. Unspecified proposals retain child ideal sizes. Explicit spacing applies
between adjacent children. Nil spacing currently uses eight points, matching the
plain AppKit representable reference; content-specific SwiftUI spacing is pending.

The wrapper reports its measured width and height to its parent. Vertical stacks
also report their child measurements, so nested horizontal and vertical layouts
use current content rather than the collection controller's initial frame.
Top, center, bottom, and explicit vertical alignment guides determine the height
envelope. First and last text baselines fall back to top and bottom for plain
AppKit representables, as observed natively; text/font baseline propagation is
pending. Negative spacing and child overflow remain unclipped.

Native and Darling SDK fixtures exercise distinct tuple children, fixed and
flexible widths, capped flexibility, five standard vertical alignments, explicit
guides, both nesting directions, retained identity, changed measurements, removal,
and ARC. The owned runtime fixture checks the same behavior without SDK insertion.

AlignmentKey bits are allocated in process registration order by native SwiftUI.
A horizontal-first reference gives vertical keys 9/11/13 and baseline keys 15/17;
a baseline-first process gives different bits. These are process-local identities,
not stable serialized ABI constants. The provider uses internally consistent
standard identities and emits genuine getters and eight-byte stored key values.
