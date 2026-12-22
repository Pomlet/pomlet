#import <AppKit/AppKit.h>
#include <stdio.h>
#include <unistd.h>

// -[NSTypesetter baselineOffsetInLayoutManager:glyphIndex:] is the distance from the bottom of the
// glyph's line fragment up to its baseline, shared by the glyphs of a line; 0 for a glyph outside
// any text container; NSRangeException past the last glyph (as observed on macOS 27.2.1).
int main(void) {
    @autoreleasepool {
        alarm(30);
        NSMutableAttributedString *text = [[NSMutableAttributedString alloc] initWithString:@"ab cd\nef"
            attributes:@{NSFontAttributeName: [NSFont userFixedPitchFontOfSize:12]}];
        [text addAttribute:NSFontAttributeName value:[NSFont systemFontOfSize:30] range:NSMakeRange(3, 1)];
        NSTextStorage *storage = [[NSTextStorage alloc] initWithAttributedString:text];
        NSLayoutManager *manager = [[NSLayoutManager alloc] init];
        NSTextContainer *container = [[NSTextContainer alloc] initWithSize:NSMakeSize(300, 300)];

        [manager addTextContainer:container];
        [storage addLayoutManager:manager];

        NSTypesetter *typesetter = [manager typesetter];
        CGFloat first = [typesetter baselineOffsetInLayoutManager:manager glyphIndex:0];
        CGFloat second = [typesetter baselineOffsetInLayoutManager:manager glyphIndex:6];

        for (NSUInteger i = 0; i < [manager numberOfGlyphs]; i++) {
            NSRect fragment = [manager lineFragmentRectForGlyphAtIndex:i effectiveRange:NULL];
            CGFloat expected = NSHeight(fragment) - [manager locationForGlyphAtIndex:i].y;
            CGFloat offset = [typesetter baselineOffsetInLayoutManager:manager glyphIndex:i];

            if (offset != expected || offset <= 0 || offset != (i < 6 ? first : second)) {
                fprintf(stderr, "BASELINE FAIL glyph %lu offset %g expected %g\n", (unsigned long) i, offset, expected);
                return 1;
            }
        }

        if (!(first > second)) {
            fprintf(stderr, "BASELINE FAIL large-font line %g not below small-font line %g\n", first, second);
            return 1;
        }

        BOOL raised = NO;
        @try {
            [typesetter baselineOffsetInLayoutManager:manager glyphIndex:50];
        } @catch (NSException *exception) {
            raised = [[exception name] isEqualToString:NSRangeException];
        }
        if (!raised) {
            fprintf(stderr, "BASELINE FAIL no NSRangeException past the end\n");
            return 1;
        }

        NSTextStorage *loose = [[NSTextStorage alloc] initWithString:@"x"];
        NSLayoutManager *uncontained = [[NSLayoutManager alloc] init];

        [loose addLayoutManager:uncontained];
        if ([[uncontained typesetter] baselineOffsetInLayoutManager:uncontained glyphIndex:0] != 0) {
            fprintf(stderr, "BASELINE FAIL glyph outside a container\n");
            return 1;
        }

        printf("BASELINE PASS\n");
    }
    return 0;
}
