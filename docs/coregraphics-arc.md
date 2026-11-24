# CoreGraphics Swift arcs

The CoreGraphics compatibility library implements the SDK's
`CGMutablePath.addArc(center:radius:startAngle:endAngle:clockwise:transform:)`
symbol. Previously that symbol resolved to an AppIntents compatibility stub:
progress phases advanced, but their moving arcs were absent.

`tools/build-coregraphics-runtime` imports the SDK's underlying Clang module while
compiling the replacement Swift overlay. This uses the SDK's actual geometry and
CF reference types. A small inline C adapter exposes `CGPathAddArc`, whose global
name the Swift importer hides. The existing CGSize conformance remains available;
its SDK equality and SwiftUI onChange probes pass in Darling.

The SDK arc fixture compares path elements, control points and raster bytes with
direct C calls, requiring nonzero coverage. Six native cases pass, both with and
without the replacement overlay. Darling passes those cases with the updated
Onyx2D primitive, including full circles, transformed paths and negative radii.

Onyx2D previously reduced both angles modulo a turn before calculating the
sweep, losing full circles and multiple turns. It now retains directed complete
turns and emits at most one turn of temporary control points at a time. The
public C regression covers zero sweeps, both directions, multiple turns through
2.5 turns, wrapped arcs, seeded paths and affine transforms: 34 native and Darling
cases pass; the previous primitive fails 26. Floating boundary behavior and
extreme finite sweeps are not a claim of exhaustive native equivalence.
