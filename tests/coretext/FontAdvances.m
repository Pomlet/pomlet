#import <Foundation/Foundation.h>
#import <CoreText/CoreText.h>
#include <assert.h>
#include <math.h>
#include <stdio.h>

int main(void) {
    @autoreleasepool {
        CTFontRef font = CTFontCreateWithName(CFSTR("Helvetica"), 14, NULL);
        assert(font != NULL);

        UniChar characters[260];
        CGGlyph glyphs[260];
        CGSize advances[260];
        for (int index = 0; index < 260; index++) {
            characters[index] = 'A' + index % 20;
        }
        assert(CTFontGetGlyphsForCharacters(font, characters, glyphs, 260));

        double returned = CTFontGetAdvancesForGlyphs(font,
            kCTFontOrientationHorizontal, glyphs, advances, 260);
        double sum = 0;
        for (int index = 0; index < 260; index++) {
            sum += advances[index].width;
        }

        puts("CHECK CTFont advances NULL output");
        fflush(stdout);
        double omitted = CTFontGetAdvancesForGlyphs(font,
            kCTFontOrientationHorizontal, glyphs, NULL, 260);
        assert(sum > 0);
        assert(fabs(returned - sum) < 0.001);
        assert(fabs(omitted - sum) < 0.001);
        assert(CTFontGetAdvancesForGlyphs(font,
            kCTFontOrientationHorizontal, glyphs, NULL, 0) == 0);

        CFRelease(font);
        puts("PASS CTFont advances sum, optional output, chunk boundaries and zero count");
    }
    return 0;
}
