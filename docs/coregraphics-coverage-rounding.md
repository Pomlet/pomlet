# Coverage rounding

Generic eight-bit coverage spans now combine source and destination weighted contributions before one nearest-rounded division by 256. Complementary coverage preserves constant colors and alpha exactly. Zero/full coverage endpoints and the upstream requested blend mode remain unchanged.

The previous implementation truncated both terms separately. Even two opaque 255-alpha inputs produced 254 under fractional coverage; nested masked draws reduced alpha further, to 253 after a second nested fill. The strict 16-case public mask fixture passes on native macOS and fails on the previous Darling provider. Its 255-alpha requirement is retained.

The private helper is reused only by O2ApplyCoverageAndMaskToSpan_largb8u_PRE and its generic unmasked counterpart. Specialized source-over/copy fastpaths, packed arithmetic helpers, float spans and blend-mode selection are unchanged. This is not a claim that every rasterizer rounding path is repaired.

CoveragePixels separately checks exact constant-color preservation under masked and unmasked source-in, strict opaque alpha, nearest-rounded partial-color controls within one 8-bit value, and zero/full-mask endpoints. MaskSamplingPixels remains an unchanged regression prerequisite. This change does not alter mask sampling bounds, viewport or caching.

The public SDK control passes on native macOS and Darling. The previous provider fails the first unmasked SourceIn constant-color assertion, producing 16/30/62/254 instead of 17/31/63/255. The strict 16-case mask fixture and the AlphaMaskPixels, ClipRestorePixels and ClipRectangleTail SDK controls also pass. Both Darwin slices retain every previous export name and flag.

The source-in controls select the generic eight-bit blend/coverage path: opaque source RGB matches the stored 17/31/63 destination. Destination-over is not used because its current backend routes through float spans. Both strict public fixtures and their builders belong to this coverage feature.
