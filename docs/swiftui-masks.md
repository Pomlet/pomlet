# SwiftUI view masks

The runtime provides genuine frozen `_MaskEffect<Mask>` and
`_MaskAlignmentEffect<Mask>` descriptors and `ViewModifier` conformances. Their
storage follows the SDK: mask only, and alignment followed by mask, respectively.
Both public `View.mask` binary overloads construct these modifiers.

The hosted modifier owns separate content and mask controller mounts. The mask
view remains offscreen and does not intercept content events. Updates preserve
mount identity when the hosted representation type matches; changing mask type
dismantles the old mask independently. Teardown releases both coordinators and
views. Color and shape/gradient masks receive content bounds; other hosted views
retain their initial size and are placed according to the requested alignment.

The mask is drawn into a cleared RGBA bitmap using AppKit's explicit-context
`displayRectIgnoringOpacity:inContext:` API. Its alpha clips content through
`CGContextClipToMask`; mask RGB has no effect. Nested mask and shape clips
intersect. Empty masks produce a transparent image. A failed image allocation or
invalid bounds cause an empty clip, so content is never exposed unmasked.

The AppKit renderer draws detached view trees, honors child transforms, hiding
and view opacity, and restores the caller's CGContext and current
NSGraphicsContext. Onyx2D rasterizes transformed mask alpha into the existing
clip coverage surface and intersects previous coverage. Graphics-state restore
reconstructs the clip. Nearest sampling is used for interpolationNone; other
qualities currently use bilinear sampling. Default inverse-gray CGImageMask
semantics are supported; custom decode arrays remain unsupported by O2Image's
existing initializer.

Remaining limitations: owned-source multi-statement result-builder syntax is
pending because this runtime does not yet declare ViewBuilder; SDK-compiled
builders use the genuine binary overload. Layout proposals beyond the existing
hosting engine's fixed/flexible handling remain pending. Offscreen drawing uses
NSView drawing methods and does not rasterize views whose only content lives in
CALayer sublayers. The detached mask does not register a visible window or
fabricate appearance events.

Regression fixtures cover SDK storage and value ARC, mount/update/dismantle
counts and identity, alignment and resizing, coordinator/view ARC, constant and
gradient alpha pixels, and transparent empty masks. Backend fixtures separately
exercise alpha levels, transformed and nested clips, graphics-state restore,
inverse image masks, view opacity, and inherited fractional clipping.
