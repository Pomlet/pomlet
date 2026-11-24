# Aspect ratio layout

`ContentMode` and `_AspectRatioLayout` match the SDK frozen fields, fit/fill case order, empty animation data, and modifier conformance. Both ratio overloads and scaled-to-fit/fill conveniences construct genuine typed modifiers.

The native controller centers a child with the largest fitting or smallest filling rectangle. It retains the child across ratio/mode updates, responds to container resizing, and dismantles its child once. Filling does not implicitly clip overflowing content.

For a nil ratio, finite positive intrinsic size supplies the ratio; an unconstrained plain child captures its initial fitting size or frame. Later layouts do not replace that fallback with the frame assigned by the modifier. SwiftUI's full unspecified-size proposal propagation through nested layout wrappers is not implemented, so that fallback is not equivalent for arbitrary wrapped views. Fractional rectangles remain unrounded; native backing pixel rounding differs by less than a point in the fixture. Nonpositive/nonfinite ratios currently use the proposed bounds rather than reproduce native invalid-size diagnostics.

Mac SDK reference frames for a 640x480 host: ratio 2 fit (0,80,640,320), fill (-160,0,960,480); ratio 0.5 fit (200,0,240,480). A 120x80 intrinsic or sizeThatFits child with nil ratio fits approximately (0,27,640,426). Owned and SDK fixtures cover metadata, fit/fill and portrait geometry, inferred ratio, resizing, mount identity and teardown. Native reference scripts are diagnostic artifacts in session scratch.
