# AppKit intrinsic metric sentinel

Both the SDK `NSViewNoIntrinsicMetric` export and the historical misspelled
`NSViewNoInstrinsicMetric` compatibility export hold the numeric CGFloat value
-1. The previous hexadecimal initializer was the IEEE double bit pattern for -1,
but C numerically converted the unsigned integer literal to CGFloat instead of
reinterpreting its bits. It consequently exported approximately 1.383e19.

A plain NSView returns (-1, -1) for intrinsicContentSize. Hosting layout must
recognize these negative values as missing dimensions and use its proposed or
fallback size. A huge positive sentinel incorrectly allocated child bounds of
1.383e19, including inside fixed frame and matched geometry wrappers.

`tests/appkit/NoIntrinsicMetric.swift` is compiled against the actual SDK and
passes on native macOS and Darling with the repaired AppKit candidate. It checks
the SDK constant and an ordinary NSView with a nonzero frame. The unchanged
matched geometry composition fixture then checks real child placement; no
SwiftUI assertion or fallback policy is changed by this repair.
