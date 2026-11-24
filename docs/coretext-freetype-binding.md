# Native FreeType binding

Darling Onyx2D and CoreText use one typed FreeType function table, initialized
once through the existing ELF loader. The table resolves all fourteen APIs from
`libfreetype.so.6`. Faces, their library, table reads, metrics and drawing therefore
use the same native implementation even when an application exports its own FT
symbols under the flat Mach-O namespace. Other Cocotron platforms retain their
ordinary FreeType bindings.

The library handle is intentionally process-lived. Required native-loader failures
retain the existing fatal bridge behavior; FreeType library initialization errors
are logged. This does not globally change an application's FreeType symbols.

## Regression

`tools/build-coretext-freetype-binding-test OUTPUT OWNED_CALIBRI_TTF` builds a
public SDK client and two deliberately failing FT interposition libraries. The
font asset is supplied by the caller and is not included in the repository. Native
verification registers that owned font for the client process only. Darling named
lookup additionally requires the owned font in its virtual standard font directory.

The client checks all eighteen Calibri character-to-glyph mappings, the `maxp`
glyph-count table, finite positive advances, and nonempty opaque bitmap drawing,
for both memory-backed and named fonts. Insert each failing interposer first under
`DYLD_FORCE_FLAT_NAMESPACE=1`: the old provider fails, while the scoped pair passes.
Test the Onyx2D and CoreText candidates together through a private framework path.

Observed controls: baseline Face interposition failed the named-font assertion;
baseline Init interposition failed memory-font construction. The paired candidate
passed both. Native and Darling mapping, table, ownership and drawing controls
passed; existing white, half-alpha, Copy, global-alpha, zero-alpha and Multiply
scalable-glyph bitmap tests also passed with the failing Face interposer.

## Limits

This does not provide complete native font metrics: the current pixel-size/hinted
Calibri advances total 101 versus native 89.2441. It does not alter face sharing,
font clipping, arbitrary glyph transforms or bitmap-only face decoding. Word run 768 confirmed all fourteen table entries in native `libfreetype`,
128 successful file-face returns, no sampled null named CTFont results, and the
actual eighteen-glyph paragraph selecting Calibri's 6444-glyph font. The window
shows the full owned paragraph upside down near the bottom. Orientation and placement
remain incorrect; usable editing remains unverified.
