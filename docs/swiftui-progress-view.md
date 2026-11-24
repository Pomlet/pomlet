# Progress views

`ProgressView<Label, CurrentValueLabel>`, `ProgressViewStyle`,
`ProgressViewStyleConfiguration`, and `CircularProgressViewStyle` have genuine
Swift descriptors, conformances, constructors, and opaque body/style exports.
All are nonfrozen SDK types; the provider owns their storage and retains typed
labels instead of depending on the SDK's private graph layout.

Word imports the empty and label closure constructors plus the circular style's
explicit tint constructor. Numeric constructors, localized/string titles, and
reconstruction from a style configuration are also implemented. Label closures
are evaluated during initialization; style configurations preserve optional
label/current-value content. Custom styles receive these configurations and
render their returned view using the existing native hosting mechanism.

Native SDK characterization establishes fraction rules: absent, negative, or
NaN quotients produce nil; positive quotients are clamped to one; zero remains
zero; positive value divided by zero is complete, while zero divided by zero is
indeterminate. The initializer without a numeric value is always indeterminate.
The default layout uses a circle for that initializer and a bar for numeric
progress. Explicit circular style chooses a ring in both modes.

The native renderer draws actual determinate bar/ring pixels and an animated
indeterminate segment/arc. It retains and updates label/current-value mounts
without replacing matching representations, and dismantles them independently.
A repeating run-loop timer runs only while an indeterminate view is attached to
a window. A weak timer target avoids retaining the view. Determinate updates,
window detachment, controller dismantling and final release invalidate it. The
timer participates in default, event-tracking and modal-panel modes.

The explicit circular tint is retained and applied to rendered pixels. The
backend's default accent comes from its existing selected-control palette;
modern dynamic appearance behavior remains pending. Native cacheDisplay
snapshots did not capture indeterminate indicators and produced grayscale
circular determinate content even with tint; they do not prove live native tint
precedence. Global View.tint environment propagation is not implemented here.

Remaining APIs: live Foundation.Progress observation, result-builder syntax for
owned-source multi-statement labels, and platform-specific styling/accessibility
behavior beyond the current native hosting engine. SDK-compiled label builders
use the genuine closure APIs.

SDK regression covers custom style/configuration dispatch, native fraction edge
cases, optional labels, constructor families, copied label ownership, and ARC.
Owned regression covers real bar/circular tint and alpha pixels, label mount
reuse/teardown, actual timer-driven changes to arc pixels, determinate and window
detachment stopping animation, and weak-target lifetime.
