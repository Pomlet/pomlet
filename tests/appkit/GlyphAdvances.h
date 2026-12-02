#include <AppKit/AppKit.h>

// Keep the deprecated public C entry point visible to the Swift regression.
static inline void pomletShowGlyphsWithAdvances(CGContextRef context,
                                              const CGGlyph *glyphs,
                                              const CGSize *advances,
                                              size_t count) {
    CGContextShowGlyphsWithAdvances(context, glyphs, advances, count);
}

static inline CGGlyph pomletFirstLayoutGlyph(NSLayoutManager *manager) {
    // A spare SDK element isolates rendering from Darling's pending NSGlyph width bug.
    NSGlyph glyphs[2] = {0, 0};
    [manager getGlyphsInRange:NSMakeRange(0, 1) glyphs:glyphs
             characterIndexes:NULL glyphInscriptions:NULL elasticBits:NULL bidiLevels:NULL];
    return (CGGlyph)glyphs[0];
}
