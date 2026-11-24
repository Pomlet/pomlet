#import <Foundation/Foundation.h>
#import <CoreText/CoreText.h>
#import <CoreGraphics/CoreGraphics.h>
#include <assert.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

static CFAttributedStringRef makeString(CFStringRef text, CTFontRef font) {
    const void *keys[] = {kCTFontAttributeName, kCTLigatureAttributeName, kCTForegroundColorFromContextAttributeName};
    int zero = 0;
    CFNumberRef ligatures = CFNumberCreate(NULL, kCFNumberIntType, &zero);
    const void *values[] = {font, ligatures, kCFBooleanTrue};
    CFDictionaryRef attributes = CFDictionaryCreate(NULL, keys, values, 3,
        &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    CFAttributedStringRef string = CFAttributedStringCreate(NULL, text, attributes);
    CFRelease(attributes);
    CFRelease(ligatures);
    return string;
}

int main(void) {
    @autoreleasepool {
        CTFontRef font = CTFontCreateWithName(CFSTR("Helvetica"), 14, NULL);
        assert(font != NULL);
        CFAttributedStringRef input = makeString(CFSTR("AB CD"), font);
        CTLineRef line = CTLineCreateWithAttributedString(input);
        assert(line != NULL);
        assert(CTLineGetTypeID() != 0 && CFGetTypeID(line) == CTLineGetTypeID());
        CTTypesetterRef setter = CTTypesetterCreateWithAttributedString(input);
        assert(setter != NULL && CTTypesetterGetTypeID() != 0);
        assert(CFGetTypeID(setter) == CTTypesetterGetTypeID());
        assert(CTTypesetterGetTypeID() != CTLineGetTypeID());
        CFRelease(input);

        CFArrayRef runs = CTLineGetGlyphRuns(line);
        assert(runs != NULL && CFArrayGetCount(runs) == 1);
        CTRunRef run = (CTRunRef)CFArrayGetValueAtIndex(runs, 0);
        assert(CFGetTypeID(run) == CTRunGetTypeID() && CTRunGetTypeID() != 0);
        assert(CTRunGetTypeID() != CTLineGetTypeID() && CTRunGetTypeID() != CTTypesetterGetTypeID());
        assert(CTRunGetGlyphCount(run) == 5 && CTLineGetGlyphCount(line) == 5);
        CGGlyph glyphs[5];
        CGSize advances[5];
        CGPoint positions[5];
        CFIndex indices[5];
        CTRunGetGlyphs(run, CFRangeMake(0, 0), glyphs);
        CTRunGetAdvances(run, CFRangeMake(0, 0), advances);
        CTRunGetPositions(run, CFRangeMake(0, 0), positions);
        CTRunGetStringIndices(run, CFRangeMake(0, 0), indices);
        double sum = 0;
        for (int index = 0; index < 5; index++) {
            assert(indices[index] == index && glyphs[index] != 0);
            assert(fabs(positions[index].x - sum) < 0.001);
            assert(advances[index].width > 0);
            sum += advances[index].width;
        }
        CGFloat ascent, descent, leading;
        assert(fabs(CTLineGetTypographicBounds(line, &ascent, &descent, &leading) - sum) < 0.001);
        assert(ascent > 0 && descent >= 0 && leading >= 0);
        assert(fabs(CTLineGetOffsetForStringIndex(line, 2, NULL) - positions[2].x) < 0.001);
        assert(CTLineGetStringIndexForPosition(line, CGPointMake(positions[1].x, 0)) == 1);
        struct { CGGlyph glyph; unsigned short sentinel; } guard = {0, 0xcafe};
        CTRunGetGlyphs(run, CFRangeMake(1, 1), &guard.glyph);
        assert(guard.glyph == glyphs[1] && guard.sentinel == 0xcafe);
        assert(CTTypesetterSuggestLineBreak(setter, 0, 0) == 1);
        assert(CTTypesetterSuggestClusterBreak(setter, 0, -1) == 1);
        double two = advances[0].width + advances[1].width + 0.01;
        assert(CTTypesetterSuggestLineBreak(setter, 0, two) == 3);
        assert(CTTypesetterSuggestClusterBreak(setter, 0, two) == 2);
        assert(CTTypesetterSuggestLineBreakWithOffset(setter, 0, two, 10) == 3);
        assert(CTTypesetterSuggestLineBreak(setter, 0, NAN) == 5);
        assert(CTTypesetterSuggestClusterBreak(setter, 0, NAN) == 1);
        CTLineRef subline = CTTypesetterCreateLine(setter, CFRangeMake(3, 2));
        assert(subline != NULL && CTLineGetStringRange(subline).location == 3);
        CTRunRef subrun = (CTRunRef)CFArrayGetValueAtIndex(CTLineGetGlyphRuns(subline), 0);
        CFIndex subindices[2];
        CTRunGetStringIndices(subrun, CFRangeMake(0, 0), subindices);
        assert(subindices[0] == 3 && subindices[1] == 4);
        CFRelease(subline);
        CFRelease(setter);
        puts("PASS typed line/run/typesetter ownership, metrics, UTF-16 indices and copy canary");

        CFAttributedStringRef initial = makeString(CFSTR("AB CD"), font);
        CFMutableAttributedStringRef mutable = CFAttributedStringCreateMutableCopy(NULL, 0, initial);
        CFRelease(initial);
        setter = CTTypesetterCreateWithAttributedString(mutable);
        CFAttributedStringReplaceString(mutable, CFRangeMake(0, 5), CFSTR("X"));
        CFRelease(mutable);
        CTLineRef snapshot = CTTypesetterCreateLine(setter, CFRangeMake(0, 0));
        assert(snapshot != NULL && CTLineGetStringRange(snapshot).length == 5);
        CFRelease(setter);
        CFRelease(snapshot);

        CFAttributedStringRef newline = makeString(CFSTR("AB\r\nCD"), font);
        setter = CTTypesetterCreateWithAttributedString(newline);
        CFRelease(newline);
        assert(CTTypesetterSuggestLineBreak(setter, 0, INFINITY) == 4);
        assert(CTTypesetterSuggestClusterBreak(setter, 0, INFINITY) == 3);
        CFRelease(setter);
        CFAttributedStringRef surrogate = makeString(CFSTR("A😀B"), font);
        setter = CTTypesetterCreateWithAttributedString(surrogate);
        CFRelease(surrogate);
        CFIndex scalarBreak = CTTypesetterSuggestClusterBreak(setter, 1, 0);
        assert(scalarBreak == 2);
        CFRelease(setter);
        puts("PASS immutable snapshot, newline ranges, word/cluster breaks and surrogate boundary");

        unsigned char pixels[128 * 64 * 4] = {0};
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        CGContextRef context = CGBitmapContextCreate(pixels, 128, 64, 8, 128 * 4, space,
            kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
        assert(context != NULL);
        CGContextSetRGBFillColor(context, 1, 0, 0, 1);
        CGContextSetTextPosition(context, 8, 24);
        CTLineDraw(line, context);
        CGPoint after = CGContextGetTextPosition(context);
        assert(fabs(after.x - 8 - sum) < 0.001 && after.y == 24);
        CGContextSetTextPosition(context, 8, 24);
        CTRunDraw(run, context, CFRangeMake(1, 1));
        after = CGContextGetTextPosition(context);
        assert(after.x == 8 && after.y == 24);
        int painted = 0;
        for (int index = 0; index < 128 * 64; index++) {
            if (pixels[index * 4 + 3] != 0) {
                assert(pixels[index * 4] > 0 && pixels[index * 4 + 1] == 0);
                painted++;
            }
        }
        assert(painted > 20);
        CGContextRelease(context);
        CGColorSpaceRelease(space);
        CFRelease(font);
        CFRelease(line);
        printf("PASS actual CoreText label bitmap drawing: %d painted pixels\n", painted);
    }
    return 0;
}
