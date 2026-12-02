#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <stddef.h>
#include <dlfcn.h>

@interface NSFont (PomletLegacyGlyphs)
- (NSUInteger)getGlyphs:(NSGlyph *)glyphs forCharacters:(unichar *)characters length:(NSUInteger)length;
@end

struct GuardedGlyph {
    uint32_t before;
    NSGlyph glyph;
    uint32_t after;
};

static struct GuardedGlyph fresh(void) {
    return (struct GuardedGlyph){0x12345678, 0, 0x87654321};
}

static void check(struct GuardedGlyph result) {
    assert(result.before == 0x12345678);
    assert(result.after == 0x87654321);
    assert(result.glyph != 0);
}

int main(void) {
    _Static_assert(sizeof(NSGlyph) == 4, "NSGlyph must match native unsigned int");
    _Static_assert(offsetof(struct GuardedGlyph, after) == 8, "canary immediately follows glyph");
    @autoreleasepool {
        NSFont *font = [NSFont systemFontOfSize:20];
        NSTextStorage *storage = [[NSTextStorage alloc] init];
        NSAttributedString *text = [[NSAttributedString alloc] initWithString:@"ABC" attributes:@{NSFontAttributeName:font}];
        [storage setAttributedString:text];
        [text release];
        NSLayoutManager *manager = [NSLayoutManager new];
        NSTextContainer *container = [[NSTextContainer alloc] initWithContainerSize:NSMakeSize(400,200)];
        [manager addTextContainer:container];
        [storage addLayoutManager:manager];
        [manager glyphRangeForTextContainer:container];
        struct GuardedGlyph result = fresh();
        assert([manager getGlyphsInRange:NSMakeRange(0,1) glyphs:&result.glyph characterIndexes:NULL glyphInscriptions:NULL elasticBits:NULL] == 1);
        check(result);
        NSGlyph expected = result.glyph;
        NSSize advance;
        [font getAdvancements:&advance forGlyphs:&result.glyph count:1];
        assert(advance.width > 0);

        if ([font respondsToSelector:@selector(getGlyphs:forCharacters:length:)]) {
            unichar character = 'A';
            result = fresh();
            assert([font getGlyphs:&result.glyph forCharacters:&character length:1] == 1);
            check(result);
            assert(result.glyph == expected);
        }

        // Native getGlyphs:range: appends an extra NSNullGlyph sentinel.
        struct { uint32_t before; NSGlyph glyphs[2]; uint32_t after; } legacy = {0x12345678,{0,0},0x87654321};
        assert([manager getGlyphs:legacy.glyphs range:NSMakeRange(0,1)] == 1);
        assert(legacy.before == 0x12345678 && legacy.after == 0x87654321);
        assert(legacy.glyphs[0] == expected);
        result = fresh();
        assert([manager getGlyphsInRange:NSMakeRange(0,1) glyphs:&result.glyph characterIndexes:NULL glyphInscriptions:NULL elasticBits:NULL] == 1);
        check(result);
        assert(result.glyph == expected);
        NSPoint first = [manager locationForGlyphAtIndex:0];
        NSPoint second = [manager locationForGlyphAtIndex:1];
        fprintf(stderr, "Geometry baseline: first=(%g,%g) second=(%g,%g)\n", first.x, first.y, second.x, second.y);

        typedef void (*ReorderGlyphs)(NSInteger,uint32_t *,const uint8_t *,NSUInteger);
        typedef void (*ProcessLine)(NSInteger,NSUInteger *,unichar *,uint8_t *,NSInteger,NSUInteger);
        ReorderGlyphs reorder = (ReorderGlyphs)dlsym(RTLD_DEFAULT,"NSBidiHelperReorderGlyphs");
        ProcessLine process = (ProcessLine)dlsym(RTLD_DEFAULT,"NSBidiHelperProcessLine");
        if (reorder && process) {
            struct {uint32_t before; uint32_t glyphs[4]; uint32_t after;} rtl = {0x12345678,{1,2,3,4},0x87654321};
            uint8_t levels[] = {1,1,1,1};
            reorder(1,rtl.glyphs,levels,4);
            assert(rtl.before == 0x12345678 && rtl.after == 0x87654321);
            for (int i=0;i<4;i++) assert(rtl.glyphs[i] == 4-i);
            struct {NSUInteger before; NSUInteger indices[4]; NSUInteger after;} indices = {0x123456789abcdef0ULL,{0,1,2,3},0xfedcba9876543210ULL};
            process(1,indices.indices,NULL,levels,NO,4);
            assert(indices.before == 0x123456789abcdef0ULL && indices.after == 0xfedcba9876543210ULL);
            for (int i=0;i<4;i++) assert(indices.indices[i] == 3-i);
            puts("PASS 32-bit bidi glyph and 64-bit index reversal canaries");
        } else {
            puts("Native AppKit has no Cocotron private bidi helper; dedicated helper gate skipped");
        }
        puts("PASS NSGlyph native width, font/layout canaries");
        [container release];
        [manager release];
        [storage release];
    }
    return 0;
}
