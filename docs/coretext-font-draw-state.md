# CoreText glyph drawing state

`CTFontDrawGlyphs` now applies the incoming context text matrix, including its
translation, to each supplied glyph origin. It restores the full text matrix
and preserves the CTM after drawing. Nonempty calls leave the selected font and
size in the context; a zero-count call changes neither and draws no pixels.
These state and positioning rules were measured with the genuine macOS 26.2 SDK
implementation. The SDK describes the positions as user-space positions; the
control additionally demonstrates the effect of the incoming text matrix.

Run `tools/build-coretext-font-state-tests` with the shared Darwin compiler
configuration to build `FontDrawState-sdk-test`. On macOS, `verify` runs the
native control. Run the same executable separately in Darling with the chosen
CoreText provider. It uses the observed 612×25 document bitmap CTM, a nonidentity
text matrix and an asymmetric F glyph. Nonzero ink and same-runtime pixel
references check transformed positioning, persistent font12 and zero-count
preservation of font32. Exact native and Darling font pixels are not compared.

The old provider fails the transformed-origin check with zero visible ink.
The native implementation, extracted candidate function and full candidate
provider pass. The candidate preserves the existing typesetter, line, run and
frame objects; only the font object is rebuilt. The cached baseline relink is
byte-identical to the installed provider (`ddd79eed86061fad1ca70bb3b3bf946d3d72300ec9bc727c05c5cfe10412aa98`).

Constructor-supplied font matrices and general affine glyph outlines remain
unsupported. The bounded Word759 probe recorded 48 font constructor entries:
38 null and 10 identity matrix arguments. Its 612×25 draw filter matched no
calls before termination; this does not establish the matrices of later draws
or exclude differently sized document surfaces. This API correction does not
establish that the malformed Word document text has been fixed.
