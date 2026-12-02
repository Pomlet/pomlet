# Preparing dirty layers before rendering

CARenderer prepares the current layer tree before rendering. It retains each
layer across its display callback, then copies that layer's children after the
callback so newly created descendants are prepared and removed objects remain
safe during traversal. Dirty layers receive displayIfNeeded once in the context
frame path.

CALayerContext makes its GL context current, prepares the tree, then assigns
texture IDs to the resulting descendants. Existing Metal preparation stays
between ID assignment and drawing. The separate prepared-render entry avoids
repeating display callbacks when a delegate leaves its layer dirty.

## Evidence

The native public CGL oracle uses an offscreen framebuffer and a committed
transaction. Its root delegate creates a dirty child; callbacks run root then
child at CATransaction.flush. Rendering adds no repeated callbacks. Red child,
white background and a transparent nil-content child produce the expected
pixels. Target preparation currently happens at render time; native transaction
commit timing is not implemented by this change.

The owned CALayerContext fixture proves the actual context path: a child created
by the root callback receives a texture ID before drawing, its image uploads
once, the resulting pixel is red, and a clean second frame does not repeat the
callbacks or upload. A delegate supplying no contents runs once per context
frame even though it remains dirty. Lifecycle-only QuartzCore fails with exit21
before preparation; the candidate passes. Actual Word714 also advances from
undisplayed AS layers to a new 612x25 text tile with a real drawLayer delegate.

## Running the fixtures

ContextPreparation.m is an owned private-API test. Compile it with the genuine
CALayerContext.h and CGSubWindow.h from the repository, the rebuilt QuartzCore
library, and the Foundation, CoreGraphics, QuartzCore, OpenGL and AppKit frameworks.
It initializes NSApplication to register Darling's native EGL display but creates
no application window. It owns and deletes its offscreen GL framebuffer and
renderbuffer before releasing the context.

NativeRendererPreparation.m uses public APIs only and runs on macOS with the
Foundation, CoreGraphics, QuartzCore and OpenGL frameworks. CGL must be available.

## Remaining renderer gaps

The successful target pixel case uses little-endian premultipliedFirst BGRA,
the format used by native layer bitmap drawing. Set POMLET_PREP_RGBA=1 to retain
the premultipliedLast/default-order red-pixel regression: the existing uploader
swaps red and blue and fails exit22. This patch does not repair image byte order.
The public renderer also lacks the context path's texture-ID assignment and
update-region APIs; public renderer completeness is not claimed. Background-color
and nil-content textured-quad behavior are separate from layer preparation.
