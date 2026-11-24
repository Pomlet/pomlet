# SwiftUI environment font

`EnvironmentValues.font` provides the genuine optional-font getter, setter, and
compiler-emitted property descriptor used by Word's external computed key path.
The default is nil, matching native SwiftUI.

The property reuses the existing private reference storage slot through an
immutable font box. Setting a copy replaces its box rather than mutating shared
state; clearing the font releases the copied environment's reference. No stored
fields are added to `EnvironmentValues`, and other environment values retain
their existing representation.

Owned and untouched SDK fixtures construct a writable font key path, read and
write optional fonts, verify copied environments remain independent, and check
that a copied environment retains the font provider after its original scope
ends, releasing it when the final environment is released. Native SwiftUI may retain
a prior font in its environment graph after the current property is cleared;
the owned immutable box releases its current reference immediately. They also
verify the eight-byte `Font` and optional-font layouts.

The current native host does not propagate environment modifiers into text
contexts. Environment font delivery and resulting text rendering remain
pending; this change supplies storage and the binary interface without claiming
those visual effects.
