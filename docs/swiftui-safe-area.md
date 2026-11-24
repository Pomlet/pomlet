# SwiftUI safe area ignoring layout

`_SafeAreaIgnoringLayout` matches the SDK's frozen layout: one `Edge.Set`
field, `Body == Never`, and `AnimatableData == EmptyAnimatableData`. The legacy
`edgesIgnoringSafeArea(_:)` API constructs the modifier and retains its child.
Its metadata and protocol conformances are genuine Swift exports.

The native host currently reports zero safe area insets. This modifier uses the
existing child-preserving `ModifiedContent` traversal; with those zero insets,
ignoring any selected edges does not expand the child. Nonzero safe area
propagation, edge-dependent expansion, and region-based `ignoresSafeArea`
remain pending.

The owned and SDK fixtures verify field layout, selected-edge copying,
animatable-data stability, child mounting and root replacement, and child ownership cleanup.
The SDK fixture also runs against Apple's SwiftUI as a reference.
