# Layer backgrounds and empty contents

CARenderer draws a layer's background color before its image. It uses
Onyx2D's existing device RGB conversion, premultiplies color components by the
color alpha and local layer opacity, and releases the converted color. Layers
without contents no longer upload or draw a textured quad. Their children still
render normally, and removing a previously uploaded image cannot show stale
texture contents.

This feature depends on the corrected public float CALayer.opacity ABI.

`tests/quartzcore/LayerBackground.m` exercises the actual private CALayerContext
render path, including delegate-created children, texture IDs and one-time
image upload. It verifies a white background, a red image, a transparent child,
monochrome half-alpha with half-opacity, and nonnil-to-nil image removal.
A renderer that draws a textured quad for layers without contents fails the
transparent-child pixel check (exit 27). The corrected renderer passes with
white 255/255/255, red 255/0/0, gray 191/191/191 and alpha 255. `tests/quartzcore/NativeLayerBackground.m` verifies the same pixels through Apple's
public CARenderer and CGL workflow. Both native and Darling tests passed.

The owned fixture uses the existing internal CALayerContext header and therefore
must link the built QuartzCore library explicitly; the public SDK does not
export that private class. It initializes NSApplication to register Darling's
native GL display, without creating or ordering a window. The framebuffer and
renderbuffer are released while the context remains current.

Remaining renderer limits include inherited opacity, transforms/bounds origin,
clipping and transaction timing. Public CARenderer texture-ID assignment is
still incomplete. The fixture uses supported host-order premultiplied-first
BGRA. `POMLET_PREP_RGBA=1` retains the failing red-pixel check for the independent
premultiplied-last RGBA texture byte-order issue; this change does not repair it.
