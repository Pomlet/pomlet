# SwiftUI alignment guide storage

`_AlignmentWritingModifier` matches the frozen SDK layout: an eight-byte
`AlignmentKey` and a retained sixteen-byte callback. Both horizontal and vertical
`alignmentGuide(_:computeValue:)` APIs preserve the typed child and emit genuine
opaque return descriptors.

`ViewDimensions` matches the native nonfrozen 48-byte layout with guide storage,
seed, measured size and proposal. It exposes width/height, standard default
horizontal and vertical guides, explicit guide lookup, and equality for copies.
The native wrapper computes the callback from mounted child dimensions and
records its result without fabricating an alignment event.

This storage change does not reposition siblings. A separate native collection
behavior change applies leading guides in vertical collections. Center/trailing
policy, vertical guides in horizontal stacks, custom alignment identifiers,
baselines, and native layout-engine identity equivalence remain pending.

Owned and SDK fixtures verify both layouts, copied closure ownership, real
callback computation during mounting, measured dimensions, all six standard
default guides, absent explicit guides, and cleanup.
