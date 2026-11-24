#import <AppKit/AppKit.h>
#import <CoreText/CoreText.h>
#include <assert.h>
#include <math.h>
#include <stdio.h>

int main(void) {
    @autoreleasepool {
        CTFontRef font = CTFontCreateWithName(CFSTR("Helvetica"), 14, NULL);
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        CGFloat redComponents[] = {1, 0, 0, 1};
        CGFloat blueComponents[] = {0, 0, 1, 1};
        CGColorRef red = CGColorCreate(space, redComponents);
        CGColorRef blue = CGColorCreate(space, blueComponents);

        NSMutableDictionary *first = [NSMutableDictionary dictionaryWithDictionary:@{
            (id)kCTFontAttributeName: (id)font,
            (id)kCTKernAttributeName: @2,
            (id)kCTLigatureAttributeName: @0,
            (id)kCTForegroundColorAttributeName: (id)red
        }];
        NSMutableAttributedString *input = [[NSMutableAttributedString alloc]
            initWithString:@"ABCD" attributes:first];
        [input setAttributes:@{
            (id)kCTFontAttributeName: [NSFont fontWithName:@"Helvetica" size:20],
            (id)kCTLigatureAttributeName: @0,
            (id)kCTForegroundColorAttributeName: (id)blue
        } range:NSMakeRange(2, 2)];

        CTTypesetterRef setter = CTTypesetterCreateWithAttributedString(
            (CFAttributedStringRef)input);
        assert(setter != NULL);
        [input replaceCharactersInRange:NSMakeRange(0, 4) withString:@"X"];
        [first setObject:@99 forKey:(id)kCTKernAttributeName];
        [input release];
        CFRelease(red);
        CFRelease(blue);

        CTLineRef line = CTTypesetterCreateLine(setter, CFRangeMake(0, 0));
        CFRelease(setter);
        assert(line != NULL && CTLineGetGlyphCount(line) == 4);
        CFArrayRef runs = CTLineGetGlyphRuns(line);
        assert(CFArrayGetCount(runs) == 2);
        CTRunRef one = CFArrayGetValueAtIndex(runs, 0);
        CTRunRef two = CFArrayGetValueAtIndex(runs, 1);
        double kern = 0;
        assert(CFNumberGetValue(CFDictionaryGetValue(CTRunGetAttributes(one),
            kCTKernAttributeName), kCFNumberDoubleType, &kern));
        assert(kern == 2 && CTRunGetStringRange(two).location == 2);

        UniChar characters[] = {'A', 'B'};
        CGGlyph glyphs[2];
        CGSize nominal[2];
        CGSize actual[2];
        CTFontGetGlyphsForCharacters(font, characters, glyphs, 2);
        CTFontGetAdvancesForGlyphs(font, kCTFontOrientationHorizontal,
            glyphs, nominal, 2);
        CTRunGetAdvances(one, CFRangeMake(0, 0), actual);
        assert(fabs(actual[0].width - nominal[0].width - 2) < 0.001);
        assert(fabs(actual[1].width - nominal[1].width - 2) < 0.001);

        CGPoint position;
        CTRunGetPositions(two, CFRangeMake(0, 1), &position);
        assert(fabs(position.x - actual[0].width - actual[1].width) < 0.001);
        CGFloat small;
        CGFloat large;
        CTRunGetTypographicBounds(one, CFRangeMake(0, 0), &small, NULL, NULL);
        CTRunGetTypographicBounds(two, CFRangeMake(0, 0), &large, NULL, NULL);
        assert(large > small);

        unsigned char pixels[128 * 64 * 4] = {0};
        CGContextRef context = CGBitmapContextCreate(pixels, 128, 64, 8,
            128 * 4, space, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
        assert(context != NULL);
        CGContextSetTextPosition(context, 8, 24);
        CTLineDraw(line, context);

        int reds = 0;
        int blues = 0;
        for (int index = 0; index < 128 * 64; index++) {
            if (pixels[4 * index] > 0) {
                reds++;
            }
            if (pixels[4 * index + 2] > 0) {
                blues++;
            }
        }
        assert(reds > 10 && blues > 10);

        CGContextRelease(context);
        CGColorSpaceRelease(space);
        CFRelease(line);
        CFRelease(font);
        printf("PASS immutable mixed attributes, NSFont bridge, native kern and colored glyph runs: red=%d blue=%d\n",
            reds, blues);
    }
    return 0;
}
