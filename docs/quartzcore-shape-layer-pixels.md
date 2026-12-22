# Shape layer pixel controls

`tools/build-shape-layer-pixel-tests` builds a native bitmap control and a Darling renderer control from the same authored scene. Native uses public CALayer.renderInContext. Darling uses caller-current CARenderer/CGL with an owned framebuffer, and initializes NSApplication only to establish the existing display connection. It creates, orders and focuses no windows and posts no input.

The scene is opaque white with integer sRGB geometry. Checks cover public defaults, mutable-path copying, colors retained after caller release, full rectangular fill/stroke, paths outside zero/small bounds, integer and fractional masks, authored image→shape→child ordering, nil/changed paths, unchanged pixels, contentsScale 2→1 cache recovery, nonzero bounds origin/anchor placement, and four combinations of own geometry flip and overridden contentsAreFlipped. All existing assertions remain strict.

Native CALayer bitmap rows are normalized vertically once to the bottom-first glReadPixels convention. This changes test readback interpretation, not layer transforms. A child shape's own geometry flag reflects the vector; overridden contentsAreFlipped does not. The root remains unflipped. The native callback renderer and Darling renderer have different supported entry points; this fixture does not claim general renderInContext or CARenderer update-rectangle support on Darling.

## Results

The native bitmap control passes all cases, and Darling's renderer passes the
same pixel scene through CGL. Its target-only partial-stroke control verifies
NSInvalidArgumentException before framebuffer modification. Native partial
stroke rendering exists, but trimming is not implemented; rejection is not
native rendering parity.

The previous QuartzCore failed at the CAShapeLayer.path getter before painting.
The LayerFlip SDK and 16-case owned layer-flip pixel controls also pass,
including fractional dimensions and nonzero bounds origins.

The Darling control requires the non-UI NSApplication display bootstrap;
without it CGL is unavailable. It uses only begin/render/end; CARenderer
`addUpdateRect:` is missing on Darling and is not added.
