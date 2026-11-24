# Flexible frame rendering

The public flexible `frame` overload and `_FlexFrameLayout` use the same retained
controller as fixed frames. A private policy separates each modifier's proposal
and reported-size rules; mounting, environment snapshots, alignment, resize and
teardown stay shared.

Native SwiftUI distinguishes one-sided constraints. A minimum can report less
than a large overflowing child's natural size; a maximum can report more than a
small child. Both bounds accept the constrained proposal. An unspecified axis
uses its ideal when supplied. Negative dimensions normalize to zero. Explicit
ideals expand an insufficient maximum and rise to a supplied minimum.

Measurement preserves infinity and NaN as the native oracle does. Invalid
nonfinite rendered axes collapse to zero at the container's visual origin;
legitimate infinite maxima accept finite parent proposals. Fixed frames retain
their separate rule that nonfinite fixed dimensions are unspecified.

`FlexFrameNativeOracle`, `FlexFrameNativeExtras` and `FlexFrameNativeVertical`
are standalone native SDK reference programs using Apple's Layout protocol.
Their recorded outputs form the 588-case `FlexFrameMeasurement` fixture, which
must be appended to the runtime source because it exercises the private retained
controller. The corpus covers both axes, nil/zero/finite/infinite proposals,
fixed and responsive children, ideals, ranges, negative/NaN dimensions and
reversed bounds. `FlexFrameLayout` provides owned and SDK rendering fixtures for
alignment, overflow pixels, infinite maxima, latest content, resize, identity
and teardown. Existing fixed-frame overflow tests cover the shared-controller
regression.

This change does not implement `fixedSize` or animate frame changes.
