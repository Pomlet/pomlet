#include <CoreText/CoreText.h>
#include <CoreGraphics/CoreGraphics.h>
#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define WIDTH 612
#define HEIGHT 25
#define BYTE_COUNT (WIDTH * HEIGHT * 4)

static CGContextRef makeContext(uint8_t *pixels, CGColorSpaceRef space, CGFontRef font) {
    CGContextRef context = CGBitmapContextCreate(pixels, WIDTH, HEIGHT, 8, WIDTH * 4,
                                                space, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    assert(context != NULL);
    CGContextSetRGBFillColor(context, 1, 0, 0, 1);
    CGContextSetFont(context, font);
    CGContextSetFontSize(context, 32);
    CGContextConcatCTM(context, CGAffineTransformMake(1, 0, 0, -1, 50, -78));

    return context;
}

static size_t alphaCount(const uint8_t *pixels, size_t firstX, size_t lastX) {
    size_t count = 0;
    for (size_t y = 0; y < HEIGHT; y++) {
        for (size_t x = firstX; x < lastX; x++)
            count += pixels[(y * WIDTH + x) * 4 + 3] != 0;
    }

    return count;
}

static void assertSameRegion(const uint8_t *actual, const uint8_t *expected,
                             size_t firstX, size_t lastX) {
    assert(alphaCount(actual, firstX, lastX) > 0);
    assert(alphaCount(expected, firstX, lastX) > 0);
    for (size_t y = 0; y < HEIGHT; y++) {
        for (size_t x = firstX; x < lastX; x++)
            assert(actual[(y * WIDTH + x) * 4 + 3] == expected[(y * WIDTH + x) * 4 + 3]);
    }
}

static void checkNonempty(CTFontRef font, CGFontRef graphics, CGGlyph glyph,
                         CGColorSpaceRef space) {
    uint8_t *actual = calloc(1, BYTE_COUNT);
    uint8_t *expected = calloc(1, BYTE_COUNT);
    assert(actual != NULL && expected != NULL);
    CGContextRef context = makeContext(actual, space, graphics);
    CGContextRef reference = makeContext(expected, space, graphics);
    CGAffineTransform original = CGAffineTransformMake(1, 0, 0, -1, 3, 4);
    CGAffineTransform ctm = CGContextGetCTM(context);
    CGContextSetTextMatrix(context, original);
    CGContextSetTextMatrix(reference, original);

    CGPoint origin = CGPointMake(22, -90);
    CGPoint input = CGPointApplyAffineTransform(origin, CGAffineTransformInvert(original));
    CTFontDrawGlyphs(font, &glyph, &input, 1, context);
    fprintf(stderr, "DRAW ink=%zu\n", alphaCount(actual, 50, 110));
    assert(alphaCount(actual, 50, 110) > 0);
    assert(CGAffineTransformEqualToTransform(CGContextGetTextMatrix(context), original));
    assert(CGAffineTransformEqualToTransform(CGContextGetCTM(context), ctm));

    CGContextSetFontSize(reference, 12);
    CGContextShowGlyphsAtPoint(reference, origin.x, origin.y, &glyph, 1);
    assertSameRegion(actual, expected, 50, 110);

    CGContextShowGlyphsAtPoint(context, 80, -90, &glyph, 1);
    CGContextShowGlyphsAtPoint(reference, 80, -90, &glyph, 1);
    assertSameRegion(actual, expected, 120, 190);
    fprintf(stderr, "NONEMPTY position, matrix, CTM and persistent font12 PASS\n");

    CGContextRelease(reference);
    CGContextRelease(context);
    free(expected);
    free(actual);
}

static void checkEmpty(CTFontRef font, CGFontRef graphics, CGGlyph glyph,
                       CGColorSpaceRef space) {
    uint8_t *actual = calloc(1, BYTE_COUNT);
    uint8_t *expected = calloc(1, BYTE_COUNT);
    assert(actual != NULL && expected != NULL);
    CGContextRef context = makeContext(actual, space, graphics);
    CGContextRef reference = makeContext(expected, space, graphics);
    CGAffineTransform original = CGAffineTransformMake(1, 0, 0, -1, 3, 4);
    CGAffineTransform ctm = CGContextGetCTM(context);
    CGContextSetTextMatrix(context, original);
    CGContextSetTextMatrix(reference, original);
    CGPoint input = CGPointMake(19, 94);

    CTFontDrawGlyphs(font, &glyph, &input, 0, context);
    assert(alphaCount(actual, 0, WIDTH) == 0);
    assert(CGAffineTransformEqualToTransform(CGContextGetTextMatrix(context), original));
    assert(CGAffineTransformEqualToTransform(CGContextGetCTM(context), ctm));

    CGContextShowGlyphsAtPoint(context, 80, -90, &glyph, 1);
    CGContextShowGlyphsAtPoint(reference, 80, -90, &glyph, 1);
    assertSameRegion(actual, expected, 120, 190);
    fprintf(stderr, "EMPTY no ink, matrix, CTM and prior font32 PASS\n");

    CGContextRelease(reference);
    CGContextRelease(context);
    free(expected);
    free(actual);
}

int main(void) {
    CTFontRef font = CTFontCreateWithName(CFSTR("Helvetica"), 12, NULL);
    assert(font != NULL);
    UniChar character = 'F';
    CGGlyph glyph = 0;
    assert(CTFontGetGlyphsForCharacters(font, &character, &glyph, 1) && glyph != 0);
    CGFontRef graphics = CTFontCopyGraphicsFont(font, NULL);
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    assert(graphics != NULL && space != NULL);

    checkNonempty(font, graphics, glyph, space);
    checkEmpty(font, graphics, glyph, space);

    CGColorSpaceRelease(space);
    CGFontRelease(graphics);
    CFRelease(font);
    puts("FONT DRAW STATE PASS");

    return 0;
}
