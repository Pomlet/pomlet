# Scalable font embedded strikes

Scalable fonts now load outline glyphs with FT_LOAD_NO_BITMAP before normal
FreeType rasterization. Bitmap-only faces retain their previous load flags.

The owned Word Calibri asset contains embedded 1-bit bitmap strikes, including
12 pixels. A direct owned runtime control proved glyph44 loads as a 6x8 MONO
bitmap with pitch1 under FT_LOAD_DEFAULT, even after a vertical FT transform.
The existing renderer reads one coverage byte per pixel and uses width as row
stride. That format is incompatible, and FreeType applies transforms only to
scalable glyph images. The old path both read beyond packed rows and drew ink
on the wrong side of the baseline.

FT_LOAD_NO_BITMAP loads an outline and renders it as GRAY with pitch6, 256 gray
levels, and the reflected bitmap origin. This uses the font's actual outlines;
it does not replace or rename fonts. General bitmap-only decoding remains pending.

## Verification

This fixture depends on the separate glyph-paint fix and its shared public SDK
source. Build with `tools/build-scalable-glyph-bitmap-test` and pass an owned
regular Calibri.ttf path for native verification. No font asset is committed.
Darling verification invokes the built probe with the owned asset, output bitmap,
a paint mode, and `native-side` (omit the last argument for zero-alpha mode).

The 16 glyph IDs and positions are the exact sampled prefix of Word's 18-glyph
paragraph call; the last two positions were not captured and are not invented.
Native white ink lies at [72,12,148,21]. The candidate lies at [73,13,147,21],
within one pixel of native font rasterization. The old path lies at [73,5,147,12]
and fails the baseline-side assertion. Opaque alpha remains255. White, translucent,
Copy, global-alpha, zero-alpha and Multiply controls all pass. A DejaVu Sans vector
control produces identical bitmap output before and after this load-flag change.

Existing signed reflection logic is unchanged and was verified in the deployed
method's machine code; no rotation/shear implementation or view geometry changed.
The native public CTM/text/font matrices and the owned Darling text-rendering
matrix identify the same requested transform. Actual Word presentation remains
the next deployment gate.
