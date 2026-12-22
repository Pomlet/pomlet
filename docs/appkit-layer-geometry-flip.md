# View backing layer geometry

AppKit configures the local backing layer flag as `view.isFlipped` XOR the
immediate owning parent view's orientation when the actual layer is attached to
that parent's layer. A detached layer uses the view's own orientation. Configure
only after layer attachment, including explicit layer replacement, so both local
orientation and existing root/child positioning use the current layer tree.

The assigned layer object and nongeometry properties remain owned by the caller.
Native controls show AppKit also normalizes geometry for an explicit custom layer,
including layer-hosting views with wantsLayer NO and custom makeBackingLayer values.
This change retains the existing root position policy; exact detached native root
position equivalence is not claimed.

`tools/build-appkit-layer-flip-tests OUTPUT` builds the public SDK control using
the shared Darwin compiler environment. `POMLET_SWIFT_MODE=verify` on macOS also
runs it offscreen. Darling staging is separate and requires the genuine QuartzCore
geometryFlipped/contentsAreFlipped implementation before this AppKit feature.

The native and Darling control covers all eight three-view flip combinations,
local flags, cumulative parity and 16 comparisons between NSView and CALayer point
conversion. It exercises attachment, reparenting, detachment, explicit layer
replacement, object identity and retained background color. Native offscreen
reparenting publishes the layer graph lazily; transition local flags are checked
after an actual frame update. Darling attaches its existing layer graph eagerly.
No window, focus or desktop operation is required. These geometry tests do not
claim framebuffer presentation; separate QuartzCore native/FBO controls verify
image orientation and placement.
