# Capsule and shape strokes

The SwiftUI compatibility runtime implements the SDK's frozen Capsule, Capsule._Inset, StrokeStyle, _StrokedShape and StrokeShapeView storage. Capsule reuses RoundedRectangle's circular and continuous geometry at half the shorter rectangle edge. The inset shape encodes its corner style in the least significant bit of its sole CGFloat, matching the SDK; reading and updating animatableData masks and preserves this bit.

StrokeShapeView keeps its SDK-shaped nested ModifiedContent storage, including the background and antialiasing setting. Strokes are actual filled CoreGraphics outlines, with dash pattern and phase applied before conversion using line width, cap, join and miter limit. The existing shape host draws this outline and retains the supplied style and background. Shape.stroke, ShapeView.stroke and the content-taking inset strokeBorder convenience compose through these types.

`tests/swiftui-shared/CapsuleStrokes.swift` is shared by the owned-runtime and SDK-client test suites. Native macOS SDK and owned runs pass geometry comparisons for both corner styles and horizontal, vertical, square and zero-width rectangles; repeated and negative insets; inset style preservation during animation; frozen layouts; StrokeStyle animation; 36 cap/join/miter/dash combinations; background copy ownership; and host updates. Native hosting may defer background release, so ownership is checked separately from mounting.

SDK 26.2 targeting x86_64 macOS 14 is the native reference. Newer StrokeBorderShapeView convenience overloads are outside this change.
