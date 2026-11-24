# CPU layer rendering

`CALayer.renderInContext:` composites a static model layer tree into the caller's
CoreGraphics context. This supplies the bitmap path used by AppKit layer updates.
It handles backgrounds, image contents, cached shape paths, affine descendants,
rounded backgrounds and borders, bounds clipping, and subtree opacity.

The receiver renders in local coordinates. Its position, anchor, transform and
geometry flipping do not place the root; descendants apply those properties.
Pending layout and display callbacks run before drawing. Background color changes
do not regenerate bitmap contents. Graphics state is restored after rendering.

`tools/build-layer-render-tests OUTPUT` builds the SDK-facing pixel fixture.
The same source passes eleven cases on macOS 26.3.1 and Darling x86_64, including
zero-height backgrounds, overflow, opacity overlap, image orientation, child
flipping, transforms, callback lifecycle, and caller state preservation.

Layer masks, shadows, filters, perspective transforms, and presentation animation
sampling are not implemented by this CPU path. Custom contents gravity and source
rectangles are absent from the current local CALayer API. These remain compatibility
work; the fixture does not establish full Core Animation support.
