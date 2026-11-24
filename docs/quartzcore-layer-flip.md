# CALayer flipped geometry

CALayer now exposes geometryFlipped and contentsAreFlipped. The local flag defaults
to NO; contentsAreFlipped is XOR parity through the receiver and its ancestors.
The new private BOOL is appended, preserving every previous ivar offset.

Coordinate conversion reflects local bounds geometry. Default bitmap display
reflects its drawing context for odd parity, retaining existing scale/origin,
bitmap-format and ownership behavior. The GL renderer reflects local geometry
and compensates texture V coordinates using accumulated parity: flipping geometry
changes child placement while CGImage contents remain physically upright. Parent
bounds origins are applied when traversing children. The projection is unchanged.

AppKit backing layers need a separately verified relative view/parent flip flag.
No Word classes or fonts are singled out. General CATransform3D rendering,
inherited opacity, clipping and unsupported texture byte formats remain outside
this change. Layer-parent lifetime cleanup is an independent prerequisite.

## Regression

`tools/build-layer-flip-tests OUTPUT [QUARTZCORE_PROVIDER]` builds two public SDK
clients. An optional provider path additionally builds the owned CALayerContext
FBO client using the same pixel fixture. Native verification is entirely offscreen:
no NSWindow, ordered view, desktop capture or application input.

LayerFlip covers eight nested flags, default values, accumulated parity,
reparenting, sixteen callback CTMs including fractional extents, contents scale
and nonzero bounds origins. LayerFlipPixels compares exact native reference
asymmetric red/blue pixels and point/rectangle conversions across sixteen cases:
eight ordinary trees and eight with nonzero bounds origins/noncenter anchors.
The owned variant uses the actual CALayerContext prepare/texture/render workflow;
public CARenderer texture assignment remains an existing independent limitation.
Images use host-order premultiplied-first bitmap format, matching default layer
bitmap display. Unsupported premultiplied-last upload is not claimed fixed.

Native and lifetime-rebased Darling controls pass. Existing default bitmap-display
priority/alpha/ownership, prepared-frame animation/exception and red/green context
merge/lifetime regressions pass. All existing export names and flags are preserved;
only the expected x64 appended ivar offset is added.

Word 16.113.26091740 run 770 now renders the full owned test paragraph upright
near the top of the page at its expected margins. The prior run placed it upside
down near the bottom. Actual layer metadata confirms the new local flip flags.
Dialog dismissal, editing, saving/reopening and incomplete ribbon/status controls
remain separate application checks.
