# Explicit glyph advances

The FreeType bitmap context now consumes the CGSize vectors supplied to
CGContextShowGlyphsWithAdvances. Positions accumulate in user space, transformed
by the device CTM; text-matrix scaling and rotation affect glyph rendering but
not these supplied position vectors. The existing FreeType font-advance path
remains in use when the advances pointer is NULL.

The SDK regression compares the complete bitmap from a two-glyph call with two
individually positioned calls. It covers horizontal and vertical advances,
scaled and rotated text matrices, and scaled and rotated CTMs. Character-to-glyph
conversion uses NSLayoutManager's existing legacy range API. The fixture reserves
a second SDK NSGlyph element to isolate rendering from a known separate ABI bug:
Darling currently declares NSGlyph as NSUInteger, while the SDK declares unsigned
int. This regression does not prove that single-element output buffers are safe;
a dedicated ABI repair and canary test are required. The small bridging
header exposes the deprecated public C drawing API to Swift; it supplies no
replacement framework implementation.

Build the untouched SDK fixture on a Mac:

    xcrun swiftc -parse-as-library -target x86_64-apple-macos14 -import-objc-header tests/appkit/GlyphAdvances.h tests/appkit/GlyphAdvances.swift -o /tmp/GlyphAdvances-sdk-test

Run the binary on macOS and under Darling with the rebuilt Onyx2D. This change
implements positioning; it does not repair the existing FreeType limitations
in glyph-outline rotation or native pair kerning.
