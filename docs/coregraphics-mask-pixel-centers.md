# Mask samples at exact pixel centers

Onyx2D's default bilinear mask sampler reads one alpha value when both computed interpolation fractions are exactly zero. Other coordinates retain the original four-sample calculation. Source bounds, mask inversion, previous-mask multiplication and clipping state restoration are unchanged.

## Verification

`tests/coregraphics/MaskPixelCenters.m` is compiled against the unmodified Apple CoreGraphics SDK and run unchanged against both providers. Integer translation, axis reflections, quarter rotation, fractional translation and a near-aligned transform cover sixteen renders with nested masks, rectangle cropping and restored state. Integer cases independently match nearest sampling; fractional translation must differ. Every render contains both drawn and clear pixels.

The baseline and candidate produced byte-identical output at both 256×192 and 525×966 mask sizes: 3,620,864 and 34,000,768 bytes respectively. Existing MaskSamplingPixels (16 cases), MaskRowPixels (24), MaskSpanPixels (18) and AlphaMaskPixels controls also passed against the candidate. The source remains a single fixture; define MASK_WIDTH/MASK_HEIGHT for the larger run.

A two-core, offline Debug build rebuilt only O2Context_builtin.m and relinked the frozen active provider object set. Relinking the unchanged baseline first reproduced the active provider byte for byte. Both architectures retain identical exported symbols/flags, imported symbols/flags and library dependencies.

## Observed performance and application limit

One paired benchmark under the same runtime limits measured 40 small renders at 1.249913 seconds before / 0.833431 after; ten window-sized renders measured 3.227392 before / 2.475810 after. These are bounded measurements, not a general throughput guarantee or evidence that Word's idle CPU problem is fixed.

Word 16.113.4 launched with the private candidate in the pomlet workspace. Its document and dialog survived a targeted tiled resize from 981/525 widths to 1019/487 and back without changing workspace or floating state. The dialog was temporarily black during redraw and later repainted. Main-thread idle CPU and prompt resize repaint remain unresolved; this optimization reduces sampled mask work without suppressing redraws.

Reproduction artifacts, build recipes, exact ABI/object audit, logs, rendered-byte dumps and captures are retained under `/tmp/pomlet-session-redraw807`. The provider is tested through a private framework override; this verification does not claim a global installation or complete Word editing support.
