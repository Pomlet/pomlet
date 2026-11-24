# Rounded rectangle shapes

`RoundedRectangle` has the SDK-frozen `cornerSize` and `style` fields, defaults to continuous corners, and exposes radius animation as `AnimatablePair<CGFloat, CGFloat>`. Its genuine Shape conformance and native body reuse the existing shape renderer. `RoundedCornerStyle` is a nonfrozen Hashable and Sendable enum.

Circular corners use one cubic per corner. Continuous corners use three cubics, native Float coefficients and independent control-point interpolation when each edge span reaches its half-dimension. Both styles clamp each radius to half the shorter rectangle dimension; nonpositive radius components produce a rectangle. Continuous corners are not replaced with circular arcs.

Twenty-two reference paths were captured from SwiftUI in the macOS 26.2 SDK with Swift 6.2.4 targeting x86_64 macOS 14. Owned and SDK fixtures compare all path elements and coordinates within 0.00002 across nonsquare radii, zero/negative radii, zero-width bounds, ordinary corners and clamping. They also verify field layout, enum tags/hash behavior, radius animation and native host updates.

Additional `InsettableShape` and `RoundedRectangularShape` APIs are not implemented in this feature. They remain pending if a caller needs those contracts.
