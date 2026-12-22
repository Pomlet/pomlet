# Local alpha rows for mask sampling

The builtin mask sampler may read two owned alpha rows during one clip application. It enables this optimization only when all inverse-transform fields are finite, the off-diagonal fields are exactly zero, and source width is 1…4096. Unsupported geometry, larger images and allocation failure retain scalar sampling. Rotation/shear sampling, viewport bounds and clip reuse are unchanged.

Each cache miss calls the existing alpha-span decoder for one complete valid row. A returned borrowed span is copied before any subsequent decoder call. Image-mask inversion applies only to valid source bytes; out-of-bounds samples remain zero. Per-pixel nearest/bilinear calculations and previous-coverage reads retain their order and arithmetic. The two buffers are freed at the end of the application, including Objective-C exception exit. No image retain, mutation, global cache or reuse across clip applications is introduced.

The 4096 cap bounds owned storage to 8192 bytes and the existing RGBA alpha-reader stack span to 16 KiB per call. It is an optimization limit, not a new image-size restriction.

MaskRowPixels supplies public RGBA and gray-mask controls with source widths 4,4096,4097, both axis reflections, nearest/bilinear interpolation and strict opaque destination alpha. Optional raw dumps permit exact prior/candidate comparisons. Its Darling-only variant supplies a decoder returning a reused borrowed buffer, reports callback counts, and accepts an optional `expect-rows` argument after the output filename. That argument requires full-row reads for widths≤4096 and scalar reads for 4097. It does not change the public SDK variant.

Existing unchanged MaskSamplingPixels, CoveragePixels, AlphaMaskPixels, ClipRestorePixels and ClipRectangleTail remain regression controls. Their rotation/shear/near-singular cases exercise the scalar fallback.

Native macOS and Darling public 24-case controls pass. Darling's borrowed-decoder 24-case controls also pass. Public and owned dumps from the previous and current providers match byte for byte, including the 4096/4097 boundary. For widths 4 and 4096, the sampled nearest/bilinear controls reduce decoder calls from 324/1296 to 3 full-row reads; width 4097 retains 324/1296 scalar reads. These are fixture call counts, not an application timing claim.

The strict 16-case MaskSamplingPixels control passes with byte-identical output, as do CoveragePixels, NamedGrayImage, AlphaMaskPixels, ClipRestorePixels and ClipRectangleTail. Both Mach-O slices retain all export names/flags, dependencies and import names/flags.
