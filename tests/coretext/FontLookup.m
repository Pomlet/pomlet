#import <Foundation/Foundation.h>
#import <CoreText/CoreText.h>
#import <CoreGraphics/CoreGraphics.h>
#include <assert.h>
#include <string.h>

static const UniChar text[] = {'H','e','l','l','o',' ','f','r','o','m',' ','D','a','r','l','i','n','g'};
static const CGGlyph expected[] = {44,286,367,367,381,3,296,396,381,373,3,24,258,396,367,349,374,336};

static void mapping(const char *label, CTFontRef font, CGGlyph *glyphs) {
    assert(CTFontGetGlyphsForCharacters(font, text, glyphs, 18));
    CGFontRef graphics = CTFontCopyGraphicsFont(font, NULL);
    fprintf(stderr, "%s count=%zu ids=", label, CGFontGetNumberOfGlyphs(graphics));
    for (size_t i = 0; i < 18; ++i)
        fprintf(stderr, "%s%u", i == 0 ? "" : ",", glyphs[i]);
    fprintf(stderr, "\n");
    CGFontRelease(graphics);
}

int main(int argc, const char **argv) {
    @autoreleasepool {
        assert(argc == 3 || argc == 4);
        NSString *path = [NSString stringWithUTF8String:argv[1]];
        NSData *data = [NSData dataWithContentsOfFile:path];
        assert(data != nil);
        CGDataProviderRef provider = CGDataProviderCreateWithCFData((CFDataRef)data);
        CGFontRef graphics = CGFontCreateWithDataProvider(provider);
        assert(graphics != NULL);
        assert(CGFontGetNumberOfGlyphs(graphics) == 6444);
        CTFontRef direct = CTFontCreateWithGraphicsFont(graphics, 12, NULL, NULL);
        CGGlyph directGlyphs[18];
        mapping("DIRECT", direct, directGlyphs);
        assert(memcmp(directGlyphs, expected, sizeof(expected)) == 0);

        if (argc == 4 && strcmp(argv[3], "register-url") == 0) {
            CFErrorRef error = NULL;
            NSURL *url = [NSURL fileURLWithPath:path];
            assert(CTFontManagerRegisterFontsForURL((CFURLRef)url,
                                                    kCTFontManagerScopeProcess,
                                                    &error));
            assert(error == NULL);
        }

        CFStringRef name = CFStringCreateWithCString(NULL, argv[2], kCFStringEncodingUTF8);
        assert(name != NULL);
        CTFontRef named = CTFontCreateWithName(name, 12, NULL);
        assert(named != NULL);
        CGGlyph namedGlyphs[18];
        mapping("NAMED", named, namedGlyphs);
        bool same = memcmp(namedGlyphs, directGlyphs, sizeof(directGlyphs)) == 0;
        fprintf(stderr, "NAMED_MATCH=%d\n", same);
        if (argc == 4) {
            assert(strcmp(argv[3], "require-match") == 0 ||
                   strcmp(argv[3], "register-url") == 0);
            assert(same);
            CGFontRef namedGraphics = CTFontCopyGraphicsFont(named, NULL);
            assert(CGFontGetNumberOfGlyphs(namedGraphics) == 6444);
            CGFontRelease(namedGraphics);
        }

        CFRelease(named);
        CFRelease(name);
        CFRelease(direct);
        CGFontRelease(graphics);
        CGDataProviderRelease(provider);
        fprintf(stderr, "FONT LOOKUP PASS\n");
    }
    return 0;
}
