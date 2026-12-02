# Pixel-aligned alpha mask spans

The mask rasterizer used the general affine sampler even for unit-scale integer
translations. It now reads bounded alpha spans directly when source and
destination pixel centers coincide. This includes vertical reflection. Horizontal
reflection, scaling, shear, rotation and fractional translations keep the existing
sampler. Float-coordinate targets also keep that path.

Sampling bounds are clipped to the source extent before integer conversion.
Spans contain at most 256 pixels. Borrowed previous-mask storage is copied before
reading the next source, grayscale masks retain their inversion, and combining
coverage uses the same integer rounding. This does not cache source pixels
between mask applications.

## Verification

The same macOS SDK clients ran against the frozen baseline and candidate:

- `MaskPixelCenters`: 22 nearest/linear, transformed, cropped and nested cases.
- `MaskSpanPixels`: RGBA and grayscale masks at decoder boundaries 255/256/257.
- `MaskRowPixels`: scaled/fractional borrowed-row and grayscale cases.

All assertions pass. Entire output buffers match byte for byte: 4,978,688,
184,320 and 55,296 bytes respectively. The loaded provider paths and UUIDs are
recorded in `/tmp/pomlet-session-mask-span815`. The paired 20-render pixel-center
benchmark measured 0.151019 seconds before and 0.087841 seconds after, with Word
temporarily stopped during both runs and resumed in a `finally` block. These are
short wall-time measurements, not a Word frame-rate or resize-latency claim.

The owned span fixture also passes with both readers forced to reuse a borrowed
buffer; the previous coverage is preserved before the next source read.

The private Word launcher is `/tmp/pomlet-word-doc-run-mask-span815.sh`. Actual
Word black frames, input and sustained CPU use remain separate acceptance checks.
Word launches with this provider and displays popup content, but a settled sample
still consumes approximately 99% of one CPU core. The optimization does not
resolve that sustained load.
