#import <AppKit/AppKit.h>
#import <CoreText/CoreText.h>
#include <assert.h>
#include <math.h>
#include <stdio.h>
#include <string.h>

static void drawFont(CTFontRef font, const CGGlyph *glyphs, unsigned char *pixels) {
    memset(pixels, 0, 96 * 48 * 4);
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixels, 96, 48, 8, 96 * 4,
            space, kCGImageAlphaPremultipliedLast);
    assert(context != NULL);
    CGContextSetRGBFillColor(context, 1, 0, 0, 1);
    const CGPoint positions[] = {{4, 12}, {28, 12}, {52, 12}};
    CTFontDrawGlyphs(font, glyphs, positions, 3, context);
    CGContextRelease(context);
    CGColorSpaceRelease(space);
}

static void checkFont(NSFont *font) {
    assert(font != nil);
    CTFontRef bridged = (CTFontRef)font;
    CTFontRef direct = CTFontCreateWithName((CFStringRef)[font fontName], [font pointSize], NULL);
    assert(direct != NULL);

    CFStringRef a = CTFontCopyPostScriptName(bridged);
    CFStringRef b = CTFontCopyPostScriptName(direct);
    assert(a != NULL && CFEqual(a, b));
    CFRelease(a); CFRelease(b);
    a = CTFontCopyFullName(bridged);
    b = CTFontCopyFullName(direct);
    assert(a != NULL && CFEqual(a, b));
    CFRelease(a); CFRelease(b);

    assert(fabs(CTFontGetSize(bridged) - CTFontGetSize(direct)) < 1e-8);
    assert(fabs(CTFontGetAscent(bridged) - CTFontGetAscent(direct)) < 1e-8);
    assert(CTFontGetDescent(bridged) >= 0);
    assert(fabs(CTFontGetDescent(bridged) - CTFontGetDescent(direct)) < 1e-8);
    assert(CTFontGetGlyphCount(bridged) == CTFontGetGlyphCount(direct));
    assert(CTFontGetUnitsPerEm(bridged) == CTFontGetUnitsPerEm(direct));

    const UniChar characters[] = {'A', 'g', 0x03a6};
    struct { CGGlyph glyphs[3]; unsigned short guard; } actual = {{0}, 0xa55a};
    CGGlyph expected[3];
    assert(CTFontGetGlyphsForCharacters(bridged, characters, actual.glyphs, 3));
    assert(CTFontGetGlyphsForCharacters(direct, characters, expected, 3));
    assert(actual.guard == 0xa55a);
    assert(memcmp(actual.glyphs, expected, sizeof(expected)) == 0);

    CGSize advances[3], reference[3];
    double sum = CTFontGetAdvancesForGlyphs(bridged, kCTFontOrientationHorizontal,
            actual.glyphs, advances, 3);
    double total = CTFontGetAdvancesForGlyphs(direct, kCTFontOrientationHorizontal,
            expected, reference, 3);
    assert(fabs(sum - total) < 1e-8);
    assert(memcmp(advances, reference, sizeof(reference)) == 0);

    unsigned char pixels[96 * 48 * 4], referencePixels[sizeof(pixels)];
    drawFont(bridged, actual.glyphs, pixels);
    drawFont(direct, expected, referencePixels);
    assert(memcmp(pixels, referencePixels, sizeof(pixels)) == 0);
    unsigned ink = 0;
    for (unsigned i = 3; i < sizeof(pixels); i += 4)
        ink += pixels[i] != 0;
    assert(ink > 0);

    CGFontRef graphics = CTFontCopyGraphicsFont(bridged, NULL);
    assert(graphics != NULL);
    assert(CGFontGetNumberOfGlyphs(graphics) == CTFontGetGlyphCount(direct));
    CGFontRelease(graphics);
    CFCharacterSetRef charset = CTFontCopyCharacterSet(bridged);
    CFCharacterSetRef referenceSet = CTFontCopyCharacterSet(direct);
    assert((charset == NULL) == (referenceSet == NULL));
    if (charset != NULL) {
        assert(CFCharacterSetIsCharacterMember(charset, 'A') ==
                CFCharacterSetIsCharacterMember(referenceSet, 'A'));
        CFRelease(charset);
        CFRelease(referenceSet);
    }
    CFRelease(direct);
}

int main(void) {
    @autoreleasepool {
        checkFont([NSFont fontWithName:@"Helvetica" size:14]);
        checkFont([NSFont boldSystemFontOfSize:23]);
        puts("PASS NSFont bridged CoreText names, metrics, glyph buffers and drawing");
    }
    return 0;
}
