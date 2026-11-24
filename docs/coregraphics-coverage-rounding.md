# Coverage rounding

Generic eight-bit coverage spans now combine source and destination weighted contributions before one nearest-rounded division by 256. Complementary coverage preserves constant colors and alpha exactly. Zero/full coverage endpoints and the upstream requested blend mode remain unchanged.

The previous implementation truncated both terms separately. Even two opaque 255-alpha inputs produced 254 under fractional coverage; nested masked draws could reduce alpha further. A separate owned bitmap diagnostic against the prior provider measured 299 pixels at alpha 254 after a nested fill, then 118 pixels at alpha 253 and 386 at alpha 254 after another fill. These were fixture measurements, not reads from the Word process. The unchanged strict 16-case public fixture passes on native macOS and fails on the prior Darling provider. Its 255-alpha requirement is retained.

The private helper is reused only by O2ApplyCoverageAndMaskToSpan_largb8u_PRE and its generic unmasked counterpart. Specialized source-over/copy fastpaths, packed arithmetic helpers, float spans and blend-mode selection are unchanged. This is not a claim that every rasterizer rounding path is repaired.

CoveragePixels separately checks exact constant-color preservation under masked and unmasked source-in, strict opaque alpha, nearest-rounded partial-color controls within one 8-bit value, and zero/full-mask endpoints. MaskSamplingPixels remains an unchanged regression prerequisite. Source patches and fixture gates are separate from the mask sampling bounds optimization; no sampling/viewport/cache behavior changes here.

The unchanged public SDK control passes on native macOS and the candidate Darling provider. The previous provider fails the first unmasked SourceIn constant-color assertion, producing16/30/62/254instead of17/31/63/255. The unchanged strict16-case mask fixture and existing AlphaMaskPixels, ClipRestorePixels and ClipRectangleTail SDK controls also pass with the candidate. Both Darwin slices compile and retain every previous export name and flag;90other cached objects remain byte-identical. Actual Word responsiveness remains a separate gate.

The source-in controls select the generic eight-bit blend/coverage path: opaque source RGB matches the stored 17/31/63 destination. Destination-over is not used because its current backend routes through float spans. Both strict public fixtures and their builders belong to this coverage feature.
