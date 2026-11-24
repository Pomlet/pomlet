# Linear gradients

`Gradient`, `Gradient.Stop` and `LinearGradient` retain the SDK's frozen field order. Stops preserve caller order and positions; the colors initializer distributes stops evenly (a single color uses position zero). LinearGradient's body is the typed rectangle shape view.

Native shape drawing now retains a solid or linear paint. Linear paint clips the actual shape path with its FillStyle rule, maps UnitPoint endpoints into shape bounds, and draws a CoreGraphics gradient with endpoint extension. Empty gradients draw nothing; single stops fill with their retained color. Foreground shape drawing honors the available environment foreground color.

CoreGraphics interpolation currently differs from macOS 26 SwiftUI's perceptual interpolation. Gradient geometry, shape clipping and alpha are rendered; perceptual color interpolation and full SwiftUI color-space policy remain pending.

The SDK probe verifies x86_64 layouts, color stop construction, copy independence and the exact body type. The owned probe also checks pixel endpoints, reversed axes, empty/single stops, shape/even-odd clipping and color-storage release after copies. Its private paint/storage access uses the builder's narrow test-only access-control flag.
