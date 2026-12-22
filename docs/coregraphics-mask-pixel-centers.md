# Mask samples at exact pixel centers

Onyx2D's default bilinear mask sampler reads one alpha value when both computed interpolation fractions are exactly zero. Other coordinates retain the original four-sample calculation. Source bounds, mask inversion, previous-mask multiplication and clipping state restoration are unchanged.

## Verification

`tests/coregraphics/MaskPixelCenters.m` is compiled against the unmodified Apple CoreGraphics SDK and run unchanged against both providers. Integer translation, axis reflections, quarter rotation, fractional translation and a near-aligned transform cover sixteen renders with nested masks, rectangle cropping and restored state. Integer cases independently match nearest sampling; fractional translation must differ. Every render contains both drawn and clear pixels.

The previous and current providers produce byte-identical output at both 256×192 and 525×966 mask sizes. Existing MaskSamplingPixels (16 cases), MaskRowPixels (24), MaskSpanPixels (18) and AlphaMaskPixels controls also pass. The source remains a single fixture; define MASK_WIDTH/MASK_HEIGHT for the larger run.

Both architectures retain identical exported symbols/flags, imported symbols/flags and library dependencies.

## Observed performance

One paired benchmark measured 40 small renders at 1.25 seconds before and 0.83 after; ten window-sized renders measured 3.23 before and 2.48 after. These are bounded measurements, not a general throughput guarantee. The optimization reduces sampled mask work without suppressing redraws.
