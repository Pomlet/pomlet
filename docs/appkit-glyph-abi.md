# AppKit glyph buffer ABI

`NSGlyph` is the native `unsigned int` type (32 bits), distinct from the 16-bit
`CGGlyph` used by CoreGraphics and CoreText. Cocotron previously used
`NSUInteger`, which gave SDK callers eight-byte stores into four-byte buffers on
x86_64. All AppKit objects must be rebuilt when changing this typedef: font
method signatures, glyph caches and typesetter fields depend on it.

The private bidi implementation handles each buffer's actual element width.
Index ordering keeps `NSUInteger` elements; glyph ordering uses 32-bit elements.
Already resolved bidi levels can be reordered without loading Unicode tables.
Text classification and character mirroring still require the genuine tables.

`tests/appkit/GlyphABI.m` is compiled against the native macOS SDK. It checks
adjacent canaries around a single glyph in the legacy
`getGlyphsInRange:glyphs:characterIndexes:glyphInscriptions:elasticBits:` API.
It also checks the conditional Cocotron font conversion method and preserves
64-bit index buffers when exercising the private bidi reorder helpers.
Darling acceptance requires both the glyph ABI and bidi canary PASS markers.

Native `getGlyphs:range:` writes an additional `NSNullGlyph` sentinel. Its test
therefore provides N+1 glyph capacity. The legacy `getGlyphsInRange` API writes
exactly N `NSGlyph` elements. The modern `properties:` API instead uses N
16-bit `CGGlyph` elements. These contracts must not be conflated.

The fixture reports `locationForGlyphAtIndex:` values separately. Its canary
PASS markers do not prove glyph position correctness. Individual glyph
positions have separate coverage in `GlyphLocations.m`. Real bitmap, tracking
and selection regression coverage is provided by `TrackingLayout.swift` and
`GlyphAdvances.swift`.

Packed glyph conversion also has a separate existing difference: native short
packing includes a terminating 16-bit zero, while Cocotron currently omits it.
Adding that terminator requires updating the caller's buffer capacity and its
interpretation of the returned byte count; this width repair does not alter
packed conversion.
