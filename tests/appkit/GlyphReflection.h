#include <AppKit/AppKit.h>

// Keep the deprecated public C entry point visible to the Swift regression.
static inline void pomletShowGlyphsWithAdvances(CGContextRef context,
                                              const CGGlyph *glyphs,
                                              const CGSize *advances,
                                              size_t count) {
    CGContextShowGlyphsWithAdvances(context, glyphs, advances, count);
}

static inline CGGlyph pomletFirstLayoutGlyph(NSLayoutManager *manager) {
    // Convert the laid-out glyph through the public legacy layout API.
    NSGlyph glyphs[2] = {0, 0};
    [manager getGlyphsInRange:NSMakeRange(0, 1) glyphs:glyphs
             characterIndexes:NULL glyphInscriptions:NULL elasticBits:NULL bidiLevels:NULL];
    return (CGGlyph)glyphs[0];
}

#include <dlfcn.h>

static inline void pomletLogGlyphMatrix(CGContextRef context) {
    // Optional diagnostic of the verified six-CGFloat Onyx affine C API.
    CGAffineTransform (*getMatrix)(void *) = dlsym(RTLD_DEFAULT, "O2ContextGetTextRenderingMatrix");
    if (getMatrix != NULL) {
        CGAffineTransform t = getMatrix((void *)context);
        fprintf(stderr, "GLYPH TRM a=%g b=%g c=%g d=%g tx=%g ty=%g\n",
                t.a,t.b,t.c,t.d,t.tx,t.ty);
    }
}
