#import <Foundation/Foundation.h>
#import <CoreText/CoreText.h>
#import <CoreGraphics/CoreGraphics.h>
#include <assert.h>
#include <math.h>
#include <stdio.h>
#include <string.h>

static void draw(CTFontRef font, CGGlyph glyph, unsigned char *pixels) {
    memset(pixels, 0, 64 * 48 * 4);
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixels, 64, 48, 8, 64 * 4,
            space, kCGImageAlphaPremultipliedLast);
    assert(context != NULL);
    CGContextSetRGBFillColor(context, 1, 1, 1, 1);
    const CGPoint position = {12, 12};
    CTFontDrawGlyphs(font, &glyph, &position, 1, context);
    CGContextRelease(context);
    CGColorSpaceRelease(space);
}

int main(void) {
    @autoreleasepool {
        CGFontRef graphics = CGFontCreateWithFontName(CFSTR("Helvetica"));
        assert(graphics != NULL);
        CTFontRef implicit = CTFontCreateWithGraphicsFont(graphics, 0, NULL, NULL);
        CTFontRef explicit = CTFontCreateWithGraphicsFont(graphics, 12, NULL, NULL);
        assert(implicit != NULL && explicit != NULL);
        assert(CTFontGetSize(implicit) == 12);
        assert(CTFontGetSize(explicit) == 12);
        assert(CTFontGetAscent(implicit) > 0);
        assert(fabs(CTFontGetAscent(implicit) - CTFontGetAscent(explicit)) < 1e-8);
        assert(fabs(CTFontGetDescent(implicit) - CTFontGetDescent(explicit)) < 1e-8);
        CFStringRef a = CTFontCopyFullName(implicit), b = CTFontCopyFullName(explicit);
        assert(a != NULL && CFEqual(a, b));
        CFRelease(a); CFRelease(b);

        const UniChar character = 'A';
        CGGlyph glyph, reference;
        assert(CTFontGetGlyphsForCharacters(implicit, &character, &glyph, 1));
        assert(CTFontGetGlyphsForCharacters(explicit, &character, &reference, 1));
        assert(glyph != 0 && glyph == reference);
        CGSize advance, expected;
        CTFontGetAdvancesForGlyphs(implicit, kCTFontOrientationHorizontal, &glyph, &advance, 1);
        CTFontGetAdvancesForGlyphs(explicit, kCTFontOrientationHorizontal, &reference, &expected, 1);
        assert(advance.width > 0 && fabs(advance.width - expected.width) < 1e-8);
        unsigned char pixels[64 * 48 * 4], referencePixels[sizeof(pixels)];
        draw(implicit, glyph, pixels);
        draw(explicit, reference, referencePixels);
        assert(memcmp(pixels, referencePixels, sizeof(pixels)) == 0);
        unsigned ink = 0;
        for (unsigned i = 3; i < sizeof(pixels); i += 4)
            ink += pixels[i] != 0;
        assert(ink > 0);
        CFRelease(implicit); CFRelease(explicit); CGFontRelease(graphics);
        puts("PASS zero graphics-font size defaults to 12pt names, metrics, advances and drawing");
    }
    return 0;
}
