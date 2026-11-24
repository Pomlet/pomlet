# Shape layer pixel controls

`tools/build-shape-layer-pixel-tests` builds a native bitmap control and a Darling renderer control from the same authored scene. Native uses public CALayer.renderInContext. Darling uses caller-current CARenderer/CGL with an owned framebuffer, and initializes NSApplication only to establish the existing display connection. It creates, orders and focuses no windows and posts no input.

The scene is opaque white with integer sRGB geometry. Checks cover public defaults, mutable-path copying, colors retained after caller release, full rectangular fill/stroke, paths outside zero/small bounds, integer and fractional masks, authored image→shape→child ordering, nil/changed paths, unchanged pixels, contentsScale 2→1 cache recovery, nonzero bounds origin/anchor placement, and four combinations of own geometry flip and overridden contentsAreFlipped. All existing assertions remain strict.

Native CALayer bitmap rows are normalized vertically once to the bottom-first glReadPixels convention. This changes test readback interpretation, not layer transforms. A child shape's own geometry flag reflects the vector; overridden contentsAreFlipped does not. The root remains unflipped. The native callback renderer and Darling renderer have different supported entry points; this fixture does not claim general renderInContext or CARenderer update-rectangle support on Darling.

## Results

The final native bitmap control passed all cases. Private QuartzCore f8d6f573bffc passed the same pixel scene through CGL. Its target-only partial-stroke control also verified NSInvalidArgumentException before framebuffer modification. Native partial stroke rendering exists, but trimming is not implemented in this slice; rejection is not native rendering parity.

Canonical 4b73 baseline failed at the CAShapeLayer.path getter before painting. Cached LayerFlip SDK and 16-case owned layer-flip pixel controls passed with the private candidate, including fractional dimensions and nonzero bounds origins. Loader records confirm the candidate provider. No deployment or actual Word caret/selection result is claimed here.

An earlier native test expected CGL row orientation directly and failed; the final run supersedes that readback assumption. A target attempt without display bootstrap returned CGL unavailable before rendering, and an unnecessary addUpdateRect hint exposed a preexisting missing selector. The final renderer path uses the approved non-UI bootstrap and supported begin/render/end calls; it does not add either missing API to production.
