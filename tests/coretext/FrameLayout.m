#import <Foundation/Foundation.h>
#import <CoreText/CoreText.h>
#import <CoreGraphics/CoreGraphics.h>
#include <assert.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

static void checkRunPlacement(CTFontRef font) {
    const void *key = kCTFontAttributeName, *value = font;
    CFDictionaryRef attributes = CFDictionaryCreate(NULL, &key, &value, 1,
            &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    CFAttributedStringRef string = CFAttributedStringCreate(NULL, CFSTR("F"), attributes);
    CTFramesetterRef setter = CTFramesetterCreateWithAttributedString(string);
    CGRect bounds = CGRectMake(4, 4, 56, 56);
    CGPathRef path = CGPathCreateWithRect(bounds, NULL);
    CTFrameRef frame = CTFramesetterCreateFrame(setter, CFRangeMake(0, 0), path, NULL);
    assert(frame != NULL && CFArrayGetCount(CTFrameGetLines(frame)) == 1);
    CTLineRef line = CFArrayGetValueAtIndex(CTFrameGetLines(frame), 0);
    CTRunRef run = CFArrayGetValueAtIndex(CTLineGetGlyphRuns(line), 0);
    CGGlyph glyph;
    CGPoint position, baseline;
    CTRunGetGlyphs(run, CFRangeMake(0, 1), &glyph);
    CTRunGetPositions(run, CFRangeMake(0, 1), &position);
    CTFrameGetLineOrigins(frame, CFRangeMake(0, 1), &baseline);
    baseline.x += bounds.origin.x;
    baseline.y += bounds.origin.y;
    CTFontRef runFont = CFDictionaryGetValue(CTRunGetAttributes(run), kCTFontAttributeName);
    CGColorSpaceRef color = CGColorSpaceCreateDeviceRGB();

    for (unsigned reflected = 0; reflected < 2; reflected++) {
        unsigned char actual[64*64*4] = {0}, reference[64*64*4] = {0};
        CGContextRef context = CGBitmapContextCreate(actual, 64, 64, 8, 256, color,
                (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
        CGContextRef expected = CGBitmapContextCreate(reference, 64, 64, 8, 256, color,
                (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
        CGContextSetRGBFillColor(context, 0, 0, 0, 1);
        CGContextSetRGBFillColor(expected, 0, 0, 0, 1);
        CGFloat direction = reflected ? -1 : 1;
        CGContextSetTextMatrix(context, CGAffineTransformMake(1, 0, 0, direction, 9, 7));
        CGContextSetTextMatrix(expected, CGAffineTransformMake(1, 0, 0, direction, baseline.x, baseline.y));
        CTFrameDraw(frame, context);
        CTFontDrawGlyphs(runFont, &glyph, &position, 1, expected);
        unsigned ink = 0, mismatch = 0;
        for (unsigned index = 3; index < sizeof(actual); index += 4) {
            ink += actual[index] > 128;
            mismatch += abs((int)actual[index] - reference[index]) > 1;
        }
        fprintf(stderr, "RUN PLACEMENT reflected=%u ink=%u mismatches=%u\n", reflected, ink, mismatch);
        assert(ink > 10 && mismatch == 0);
        CGContextRelease(expected);
        CGContextRelease(context);
    }
    CGColorSpaceRelease(color);
    CFRelease(frame); CGPathRelease(path); CFRelease(setter);
    CFRelease(string); CFRelease(attributes);
}

int main(void) {
    @autoreleasepool {
        fputs("FRAME LAYOUT ENTER\n", stderr);
        CTFontRef font = CTFontCreateWithName(CFSTR("Helvetica"), 14, NULL);
        checkRunPlacement(font);
        const void *key = kCTFontAttributeName, *value = font;
        CFDictionaryRef textAttributes = CFDictionaryCreate(NULL, &key, &value, 1,
            &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
        CFAttributedStringRef string = CFAttributedStringCreate(NULL,
            CFSTR("one two three\nfour five six"), textAttributes);
        CFIndex length = CFAttributedStringGetLength(string);
        CTTypesetterRef typesetter = CTTypesetterCreateWithAttributedString(string);
        CTFramesetterRef setter = CTFramesetterCreateWithTypesetter(typesetter);
        assert(CTFramesetterGetTypesetter(setter) == typesetter);
        assert(CFGetTypeID(setter) == CTFramesetterGetTypeID());
        assert(CTFramesetterGetTypeID() != CTTypesetterGetTypeID());
        CFRelease(typesetter); CFRelease(string); CFRelease(textAttributes); CFRelease(font);

        CFRange fit;
        CGSize size = CTFramesetterSuggestFrameSizeWithConstraints(setter,
            CFRangeMake(0, 0), NULL, CGSizeMake(70, 500), &fit);
        assert(isfinite(size.width) && isfinite(size.height) && size.width > 0 && size.height > 0);
        assert(fit.location == 0 && fit.length == length);
        CGRect rectangle = CGRectMake(11, 12, 70, ceil(size.height) + 1);
        assert(rectangle.size.height + rectangle.origin.y < 127);
        CGPathRef path = CGPathCreateWithRect(rectangle, NULL);
        CFMutableDictionaryRef attributes = CFDictionaryCreateMutable(NULL, 0,
            &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
        CFDictionarySetValue(attributes, CFSTR("pomlet-frame-probe"), CFSTR("snapshot"));
        CTFrameRef frame = CTFramesetterCreateFrame(setter, CFRangeMake(0, 0), path, attributes);
        assert(frame != NULL && CTFrameGetPath(frame) == path);
        assert(CFGetTypeID(frame) == CTFrameGetTypeID() && CTFrameGetTypeID() != CTFramesetterGetTypeID());
        assert(CTFrameGetFrameAttributes(frame) == attributes);
        CFDictionaryRemoveAllValues(attributes);
        assert(CFDictionaryGetCount(CTFrameGetFrameAttributes(frame)) == 0);
        CFDictionarySetValue(attributes, CFSTR("pomlet-frame-probe"), CFSTR("snapshot"));
        assert(CFDictionaryGetValue(CTFrameGetFrameAttributes(frame), CFSTR("pomlet-frame-probe")) != NULL);
        assert(CFEqual(CFDictionaryGetValue(CTFrameGetFrameAttributes(frame), CFSTR("pomlet-frame-probe")), CFSTR("snapshot")));
        CFRelease(attributes); CGPathRelease(path);
        CFRange requested = CTFrameGetStringRange(frame), visible = CTFrameGetVisibleStringRange(frame);
        assert(requested.location == 0 && requested.length == length && visible.location == 0 && visible.length == length);
        CFArrayRef lines = CTFrameGetLines(frame);
        CFIndex count = CFArrayGetCount(lines);
        assert(count >= 2);
        CGPoint *origins = calloc(count, sizeof(CGPoint));
        CTFrameGetLineOrigins(frame, CFRangeMake(0, 0), origins);
        CFIndex next = 0;
        for (CFIndex index = 0; index < count; index++) {
            CTLineRef line = CFArrayGetValueAtIndex(lines, index);
            CFRange range = CTLineGetStringRange(line);
            assert(range.location == next && range.length > 0);
            next += range.length;
            CGFloat ascent, descent, leading;
            CTLineGetTypographicBounds(line, &ascent, &descent, &leading);
            assert(isfinite(origins[index].x) && isfinite(origins[index].y));
            assert(origins[index].x == 0 && origins[index].y >= descent - 0.001);
            assert(origins[index].y + ascent <= rectangle.size.height + 0.001);
            if (index != 0) assert(origins[index].y < origins[index-1].y);
            CFArrayRef runs = CTLineGetGlyphRuns(line);
            assert(CFArrayGetCount(runs) > 0);
            CTRunRef run = CFArrayGetValueAtIndex(runs, 0);
            assert(CTRunGetGlyphCount(run) > 0);
            CFIndex glyphCount = CTRunGetGlyphCount(run);
            CFIndex *indices = calloc(glyphCount, sizeof(CFIndex));
            CGSize *advances = calloc(glyphCount, sizeof(CGSize));
            CGPoint *positions = calloc(glyphCount, sizeof(CGPoint));
            CTRunGetStringIndices(run, CFRangeMake(0, 0), indices);
            CTRunGetAdvances(run, CFRangeMake(0, 0), advances);
            CTRunGetPositions(run, CFRangeMake(0, 0), positions);
            assert(indices[0] >= range.location && indices[0] < range.location + range.length);
            assert(isfinite(advances[0].width) && isfinite(positions[0].x));
#ifdef POMLET_DARLING
            assert(CTRunGetStringIndicesPtr(run) != NULL && CTRunGetAdvancesPtr(run) != NULL && CTRunGetPositionsPtr(run) != NULL);
            assert(CTRunGetStringIndicesPtr(run)[0] == indices[0]);
#endif
            free(indices); free(advances); free(positions);
        }
        assert(next == length);
        free(origins);

        path = CGPathCreateWithRect(CGRectMake(0, 0, 70, 1), NULL);
        CTFrameRef shortFrame = CTFramesetterCreateFrame(setter, CFRangeMake(0, 0), path, NULL);
        assert(shortFrame != NULL && CFArrayGetCount(CTFrameGetLines(shortFrame)) == 0);
        assert(CTFrameGetVisibleStringRange(shortFrame).length == 0);
        CFRelease(shortFrame); CGPathRelease(path);
        CGSize shortSize = CTFramesetterSuggestFrameSizeWithConstraints(setter,
            CFRangeMake(0, 0), NULL, CGSizeMake(70, 1), &fit);
        assert(shortSize.width == 0 && shortSize.height == 0 && fit.length == 0);
        CGSize zeroConstraint = CTFramesetterSuggestFrameSizeWithConstraints(setter,
            CFRangeMake(0, 0), NULL, CGSizeZero, &fit);
        assert(zeroConstraint.width > 0 && zeroConstraint.height > 0 && fit.length == length);
#ifdef POMLET_DARLING
        CGMutablePathRef nonrect = CGPathCreateMutable();
        CGPathMoveToPoint(nonrect, NULL, 0, 0); CGPathAddLineToPoint(nonrect, NULL, 60, 0);
        CGPathAddLineToPoint(nonrect, NULL, 30, 60); CGPathCloseSubpath(nonrect);
        assert(CTFramesetterCreateFrame(setter, CFRangeMake(0, 0), nonrect, NULL) == NULL);
        CGPathRelease(nonrect);
        int progression = kCTFrameProgressionRightToLeft;
        CFNumberRef option = CFNumberCreate(NULL, kCFNumberIntType, &progression);
        const void *optionKey = kCTFrameProgressionAttributeName, *optionValue = option;
        CFDictionaryRef unsupported = CFDictionaryCreate(NULL, &optionKey, &optionValue, 1,
            &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
        path = CGPathCreateWithRect(rectangle, NULL);
        assert(CTFramesetterCreateFrame(setter, CFRangeMake(0, 0), path, unsupported) == NULL);
        CGPathRelease(path); CFRelease(unsupported); CFRelease(option);
#endif
        CFRelease(setter);
        CFArrayRef retainedLines = CFRetain(lines);

        unsigned char *pixels = calloc(128 * 128, 4);
        CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
        CGContextRef context = CGBitmapContextCreate(pixels, 128, 128, 8, 512, colorSpace,
            kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
        CGColorSpaceRelease(colorSpace);
        assert(context != NULL);
        CGContextSetRGBFillColor(context, 1, 1, 1, 1);
        CGContextFillRect(context, CGRectMake(0, 0, 128, 128));
        CGContextSetTextMatrix(context, CGAffineTransformIdentity);
        CTFrameDraw(frame, context);
        unsigned dark = 0, minX = 128, minY = 128, maxX = 0, maxY = 0;
        for (unsigned y = 0; y < 128; y++) for (unsigned x = 0; x < 128; x++) {
            const unsigned char *pixel = pixels + y * 512 + x * 4;
            if (pixel[0] < 180 && pixel[1] < 180 && pixel[2] < 180) {
                dark++;
                if (x < minX) minX = x; if (x > maxX) maxX = x;
                if (y < minY) minY = y; if (y > maxY) maxY = y;
            }
        }
        assert(dark > 20 && minX >= 11 && maxX < 82 && minY > 0 && maxY < 127);
        assert(maxY - minY + 1 <= ceil(rectangle.size.height));
        printf("CORETEXT RECT FRAME OWNERSHIP RANGES HEIGHT OPTIONS PIXELS PASS lines=%ld size=%.3fx%.3f dark=%u bbox=%u,%u,%u,%u\n",count,size.width,size.height,dark,minX,minY,maxX,maxY);
        CFRelease(frame);
        assert(CTLineGetGlyphCount(CFArrayGetValueAtIndex(retainedLines, 0)) > 0);
        CFRelease(retainedLines); CGContextRelease(context); free(pixels);
    }
    return 0;
}
