# Shape backgrounds

The frozen background shape modifiers store their style, shape and FillStyle in SDK order. Both Shape and InsettableShape background APIs preserve their distinct concrete modifier and opaque-return descriptors. Default BackgroundStyle is a genuine empty ShapeStyle rendered with the native window background color; explicit styles use the existing solid/gradient renderer.

RoundedRectangle now provides its genuine InsettableShape conformance and frozen nested _Inset storage (base then amount; size/stride32). Animation is ((cornerWidth,cornerHeight),amount). Insets accumulate, shrink or expand bounds, and subtract from both corner dimensions. If either adjusted corner dimension is nonpositive, the existing rounded path returns a rectangle. Overlarge insets normalize Cocotron's negative stored extents to CGRectNull. Existing RoundedRectangle.path is unchanged.

Shape backgrounds use the existing NativeLayersController with the primary child above a secondary shape fill. Both layers resize with the container. The background fills the current bounds without an implicit inset; an explicitly inset shape supplies its own smaller path. Updates retain the primary child and update or replace the background representation as needed.

The SDK probe checks frozen layouts (Color/RoundedRectangle modifier size27/stride32), copies/ownership, inset and animation geometry in both styles, negative/zero/overlarge insets and all four opaque-return APIs. The owned probe starts through the real background API and verifies offscreen pixels for foreground-over-background order, rounded transparency, full-edge fill, explicit insets, default background painting, resizing and child lifecycle. Native SDK and isolated HEAD-owned runs pass.
