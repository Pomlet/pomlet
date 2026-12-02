// Asking twice for a substitute font that covers the same text gives the same graphics font, so
// text layout does not reopen its face and reread its advances each time.
#import <Foundation/Foundation.h>
#import <CoreText/CoreText.h>
#include <stdio.h>
#include <stdlib.h>

static unsigned checks;
static void check(BOOL value, const char *name) {
    if (!value) {
        fprintf(stderr, "FAIL %s\n", name);
        exit(1);
    }
    ++checks;
}

int main(void) {
    @autoreleasepool {
        CTFontRef base = CTFontCreateWithName(CFSTR("Helvetica"), 14, NULL);
        CFStringRef text = CFSTR("中文");
        CTFontRef first = CTFontCreateForString(base, text, CFRangeMake(0, 2));
        if (first == NULL || first == base) {
            printf("SKIP FallbackFontShared: no substitute font for the sample\n");
            return 0;
        }
        CTFontRef second = CTFontCreateForString(base, text, CFRangeMake(0, 2));
        check(second != NULL, "second substitute");

        CGFontRef a = CTFontCopyGraphicsFont(first, NULL);
        CGFontRef b = CTFontCopyGraphicsFont(second, NULL);
        check(a == b, "same graphics font");

        CGGlyph glyphs[2];
        UniChar characters[2] = {0x4E2D, 0x6587};
        check(CTFontGetGlyphsForCharacters(second, characters, glyphs, 2), "the substitute covers the text");

        CGFontRelease(a);
        CGFontRelease(b);
        CFRelease(first);
        CFRelease(second);
        CFRelease(base);
    }
    printf("PASS FallbackFontShared (%u checks)\n", checks);
    return 0;
}
