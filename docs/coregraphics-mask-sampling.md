# Mask sampling bounds

The builtin clip-to-mask renderer still allocates and clears the full destination coverage surface. Its sampling loop now intersects the current viewport with a conservative forward-transformed image support box. Pixels outside that box retain the same zero coverage as before. Viewport, clipping order, interpolation, inverted image masks, clip reuse and previous-coverage multiplication remain unchanged.

The support box includes a half source pixel and a device pixel margin. Bounds are clamped to the existing loop interval before integer conversion. Nonfinite corners or estimated amplified inverse rounding fall back to the original full interval; they do not reject the transform.

The public MaskSamplingPixels fixture covers fractional translation, scale, rotation, shear, reflection, nested clipping, nearest/bilinear interpolation, offscreen and empty masks, and a near-singular transform. Optional output files permit byte-exact before/after comparisons. Native controls prove meaningful opaque-target pixels; byte equality with native interpolation is not assumed.

Profiling a popup redraw showed eight initial clip applications taking 38–53 ms each while reusing the same 640×480 mask image; this motivated the bound. The optimization does not claim the entire display delay is resolved. The unchanged public 16-case fixture passes on native macOS. Previous and current Darling providers pass, and their complete outputs match byte for byte.
