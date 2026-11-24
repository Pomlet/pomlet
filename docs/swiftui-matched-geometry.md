# Matched geometry

`_MatchedGeometryEffect<ID>` preserves the SDK frozen fields and typed ID. An
Int specialization has size 41, stride 48, namespace offset 8 and argument tuple
offset 16. Property bits are position 1 and size 2.

A window retains a registry keyed by namespace and hashed ID. Members and
observed ancestor views are weak. Source geometry uses window coordinates;
destination anchor aligns to the source's own anchor. Size-only effects preserve
the destination origin. The wrapper transparently measures its retained child,
keeps the parent allocation unchanged, and does not clip its displaced child.

The registry observes supported frame notifications on the union of live member
ancestor chains. Original notification flags are restored only when the last
interested member leaves. Frame callbacks are guarded per identity group to avoid
recursive placement, and a coalesced main-loop reconciliation catches the end of
an ancestor layout pass. Dismantling unregisters the member, cancels its timer,
and restores its independent geometry. The retained registry does not retain
members or class-valued IDs after their final member leaves.

A changed `.animation(_:value:)` establishes a scoped transaction for matched
geometry updates. Existing animation duration and curve storage is unchanged.
Actual child frames interpolate in window coordinates using a main-loop timer
and elapsed time. An interruption starts from the currently displayed frame;
ancestor movement preserves that frame. Detach stops animation. Native SDK easing
controls measured from animation values are linear, easeIn (.42,0,1,1), easeOut
(0,0,.58,1), and easeInOut (.42,0,.58,1).

Native SDK and owned composition probes cover every position/size property
combination at center, topLeading and bottomTrailing anchors; an animated scene
checks the unchanged initial world frame, an intermediate position and
size, and the exact final source frame. The owned lifecycle probe covers timer
interruption, detach/remount, source removal, shared ancestor flag restoration,
measurement, controller ARC, and nested notification settling. Fixed frame and HStack hosted layout are required
composition dependencies.

Multiple simultaneous sources with the same key are ambiguous in native SwiftUI.
The current registry chooses the first live source deterministically. This does
not implement arbitrary transitions or a general SwiftUI animation renderer;
its scoped interpolation currently applies to matched geometry.
