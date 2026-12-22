# CoreText glyph drawing state

`CTFontDrawGlyphs` now applies the incoming context text matrix, including its
translation, to each supplied glyph origin. It restores the full text matrix
and preserves the CTM after drawing. Nonempty calls leave the selected font and
size in the context; a zero-count call changes neither and draws no pixels.
These state and positioning rules were measured with the genuine macOS 26.2 SDK
implementation. The SDK describes the positions as user-space positions; the
control additionally demonstrates the effect of the incoming text matrix.

Run `tools/build-coretext-font-state-tests` with the shared Darwin compiler
configuration to build `FontDrawState-sdk-test` from `tests/coretext/FontDrawState.m`. On macOS, `verify` runs the
native control. Run the same executable separately in Darling with the chosen
CoreText provider. It uses a 612×25 bitmap CTM, a nonidentity
text matrix and an asymmetric F glyph. Nonzero ink and same-runtime pixel
references check transformed positioning, persistent 12-point font and
zero-count preservation of a 32-point font. Exact native and Darling font pixels are not compared.

The old provider fails the transformed-origin check with zero visible ink; native
macOS and the fixed provider pass. The existing typesetter, line, run and frame
objects are unchanged.

Constructor-supplied font matrices and general affine glyph outlines remain
unsupported.
