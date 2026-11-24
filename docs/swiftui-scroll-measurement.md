# ScrollView measurement and retained document fitting

`NativeScrollContent.sizeThatFits` now measures its mounted content with scrolling
axes unspecified. The reported viewport uses an offered scrolling dimension when
present, otherwise the content's ideal dimension. Non-scrolling dimensions remain
the content's measured dimensions, including fixed overflow and narrower content.

Native SDK oracles cover vertical, horizontal and both axes with ideal, zero,
infinite, finite and one-unspecified-axis proposals. Fixed1000x1200 preserves
oversized non-scrolling dimensions. Fixed20x30 and short Text preserve undersized
non-scrolling dimensions: vertical offered320x240 reports20x240, not320x240.

A retained `NativeScrollView` resize callback refits the same mounted document
using current contentSize. Supported content is measured anew, including wrapping.
Representables without a sizeThatFits result retain their authored dimensions on
scrolling axes and follow viewport dimensions on other axes. An in-progress guard
prevents resize recursion; callback ownership is weak. Document autoresizing no
longer competes with measured fitting.

Linux-built owned gates passed24 native oracle cases, fixed overflow, scrolling
beyond the viewport, retained resize and dismantle. A wrapped text document changed
625x894 ->305x1945 ->502x1128 as its viewport resized, keeping document identity.
Existing ScrollView axes/update/coordinator-cleanup checks also passed. The same
oracle fixture on pre-change source exited21 because measurement was absent.

This fixes inner scroll measurement/document fitting. It does not add AppKit
constraint solving or force outer host/window dimensions. Current Word text traces
showed correct outer hosting adoption but stale inner640x480 defaults, motivating
this change. The parent's actual Word workflow remains the deployment gate.
