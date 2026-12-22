# Glyph paint and coverage

FreeType glyph drawing now primes the existing paint/blend dispatch from the
current graphics state. It uses the resulting paint, including global alpha,
instead of retaining the previous shape's opaque Copy optimization. The byte
coverage path rounds the combined 0..255 interpolation once; independently
truncated products previously turned opaque destination alpha 255 into 254.

Modes without an 8-bit blend callback use the existing float blend implementation
through bounded temporary storage and existing byte/float conversions. Requested
Copy and Multiply remain distinct; no mode is forced to Normal.

## Verification

`tools/build-coretext-glyph-paint-test <output-directory> <owned-DejaVuSans.ttf>`
builds the public SDK fixture and runs it on native macOS. Linux builds only;
run the resulting Mach-O separately in Darling with the owned asset path, an
output bitmap path, and each mode: white, half, copy-half, global-half, zero,
multiply. No font binary is included or installed by the test.

The fixture primes an opaque gray destination with a real fill, then draws a
known glyph prefix. Every Normal/global-alpha destination pixel must remain
opaque, zero alpha must leave no ink, Copy must produce nonopaque pixels, and
red Multiply must change green/blue without brightening red as Normal would.
Both opaque and translucent nonzero cases require actual ink. Float-only Multiply
also exercises the new dispatch fallback. Native macOS and the fix pass all six.
Unchanged Darling fails white/half destination opacity and Multiply color.

Glyph raster coverage can vary by font backend. The Copy control checks its
permitted alpha interval rather than assuming a small glyph contains a fully
covered pixel. It does not relax the exact 255 opaque-destination invariant.

This change does not repair clip-mask handling, bitmap-only font decoding, or
scalable fonts' embedded packed bitmap strikes. Those are separate issues;
the independent fixture uses DejaVu Sans vector glyphs to avoid the known strike
reader problem. It does not claim pixel-identical native glyph antialiasing.
