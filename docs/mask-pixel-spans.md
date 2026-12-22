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

The same macOS SDK clients run against the previous and current providers
(`tools/build-mask-span-tests`, `tools/build-mask-row-tests`):

- `MaskPixelCenters`: 22 nearest/linear, transformed, cropped and nested cases.
- `MaskSpanPixels`: RGBA and grayscale masks at decoder boundaries 255/256/257.
- `MaskRowPixels`: scaled/fractional borrowed-row and grayscale cases.

All assertions pass and entire output buffers match the previous provider byte
for byte. A 20-render pixel-center benchmark took about 40% less wall time; this
is not a frame-rate or resize-latency claim.

The owned span fixture also passes with both readers forced to reuse a borrowed
buffer; the previous coverage is preserved before the next source read.

The optimization does not resolve sustained CPU load in a settled application.
