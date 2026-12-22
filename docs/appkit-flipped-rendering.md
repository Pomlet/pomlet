# Explicit view rendering and flipped coordinates

The explicit NSView bitmap renderer converts the root view's coordinates
when its flippedness differs from the supplied context. The flip uses the actual
bounds origin and height. Recursive children already have a relative view
transform, so the private recursive helper does not apply a second flip.

Rendering pushes each view onto the existing NSGraphicsContext focus stack.
This supplies the correct isFlipped value to text layout without replacing the
context or changing its graphics port or screen mode. The focus stack, current
context and CGContext state are restored after rendering.

Without this, text layout saw an unflipped context while its child coordinate
transform was flipped; layout sizes and point/rectangle conversions themselves
were correct. Grouped text also depends on a separate FreeType
transparency-layer surface correction.

The native SDK fixture covers flipped and unflipped parents, a flipped text field
and an unflipped sibling, nonzero bounds origins, both caller context flags, and
an existing scaled/translated CTM. It checks visible ink, per-view flipped
metadata, and restoration of context/screen flags. Run with --require-state under
Darling to additionally verify the renderer's existing caller-CTM preservation;
native AppKit leaves a root coordinate conversion in that CTM in some cases.

Build the SDK fixture on a Mac:

    tools/darwin-swiftc -parse-as-library tests/appkit/MixedTextFlip.swift -o OUTPUT_DIRECTORY/MixedTextFlip-sdk-test

The unchanged hosted symbol/text/rectangle/shadow fixture separately checks that
all colored content and opaque black text remain present in the whole bitmap.

With the FreeType correction, native and Darling both preserve visible text for
all four direct/whole supplied-context captures; Darling also passes the
caller-state assertions. The whole shadow composite passes its colored and
opaque black checks.

A native child overriding the public explicit-context display method records
zero calls when its parent renders recursively, while its draw method runs.
The private recursive helper therefore preserves the native hook behavior.
