#import <AppKit/AppKit.h>
#include <assert.h>
#include <math.h>
#include <stdio.h>

static void measure(NSString *label, NSAttributedString *text) {
    NSTextStorage *storage = [NSTextStorage new];
    [storage setAttributedString:text];

    NSLayoutManager *manager = [NSLayoutManager new];
    NSTextContainer *container = [[NSTextContainer alloc]
        initWithContainerSize:NSMakeSize(400, 200)];
    [manager addTextContainer:container];
    [storage addLayoutManager:manager];

    NSRange all = [manager glyphRangeForTextContainer:container];
    NSPoint positions[all.length];
    NSGlyph glyphs[all.length];
    assert([manager getGlyphsInRange:all
                            glyphs:glyphs
                  characterIndexes:NULL
                 glyphInscriptions:NULL
                       elasticBits:NULL] == all.length);

    printf("%s glyphs%lu:", [label UTF8String], (unsigned long)all.length);
    for (NSUInteger index = 0; index < all.length; index++) {
        positions[index] = [manager locationForGlyphAtIndex:index];
        assert(isfinite(positions[index].x) && isfinite(positions[index].y));

        NSRange range;
        NSRect line = [manager lineFragmentRectForGlyphAtIndex:index
                                               effectiveRange:&range];
        NSRect bounds = [manager boundingRectForGlyphRange:NSMakeRange(index, 1)
                                          inTextContainer:container];
        printf(" [%lu loc%.3f,%.3f line%.3f,%.3f span%lu,%lu rect%.3f,%.3f]",
               index, positions[index].x, positions[index].y,
               line.origin.x, line.size.width, range.location, range.length,
               bounds.origin.x, bounds.size.width);
    }
    puts("");

    if ([label isEqualToString:@"multiline"] ||
        [label isEqualToString:@"indented multiline"]) {
        assert(fabs(positions[0].x - positions[4].x) < 0.05);
        assert(fabs(positions[0].y - positions[4].y) < 0.05);
    } else if ([label isEqualToString:@"RTL"]) {
        assert(positions[0].x > positions[1].x && positions[1].x > positions[2].x);
    } else if ([label isEqualToString:@"mixed RTL"]) {
        assert(positions[0].x < positions[2].x &&
               positions[2].x < positions[1].x &&
               positions[1].x < positions[3].x);
    } else {
        for (NSUInteger index = 0; index + 1 < all.length; index++) {
            NSDictionary *attributes = [text attributesAtIndex:index
                                                 effectiveRange:NULL];
            NSFont *font = attributes[NSFontAttributeName];
            CGFloat kern = [attributes[NSKernAttributeName] doubleValue];
            CGFloat expected = [font advancementForGlyph:glyphs[index]].width + kern;
            assert(fabs((positions[index + 1].x - positions[index].x) - expected) < 0.05);
        }
    }

    [container release];
    [manager release];
    [storage release];
}

int main(void) {
    @autoreleasepool {
        NSFont *font = [NSFont systemFontOfSize:20];
        for (NSNumber *kern in @[@0, @4, @-2]) {
            measure([NSString stringWithFormat:@"ABC tracking%@", kern],
                [[[NSAttributedString alloc] initWithString:@"ABC"
                    attributes:@{NSFontAttributeName:font, NSKernAttributeName:kern}]
                    autorelease]);
        }

        NSMutableAttributedString *mixed = [[[NSMutableAttributedString alloc]
            initWithString:@"WiABC" attributes:@{NSFontAttributeName:font}] autorelease];
        [mixed addAttribute:NSKernAttributeName value:@4 range:NSMakeRange(0, 2)];
        [mixed addAttribute:NSKernAttributeName value:@-2 range:NSMakeRange(2, 2)];
        measure(@"mixed", mixed);

        measure(@"multiline", [[[NSAttributedString alloc] initWithString:@"ABC\nABC"
            attributes:@{NSFontAttributeName:font}] autorelease]);

        NSMutableParagraphStyle *paragraph = [[[NSMutableParagraphStyle alloc] init] autorelease];
        paragraph.firstLineHeadIndent = 50;
        paragraph.headIndent = 20;
        measure(@"indented multiline", [[[NSAttributedString alloc] initWithString:@"ABC\nABC"
            attributes:@{NSFontAttributeName:font, NSParagraphStyleAttributeName:paragraph}]
            autorelease]);

        measure(@"RTL", [[[NSAttributedString alloc] initWithString:@"אבג"
            attributes:@{NSFontAttributeName:font}] autorelease]);
        measure(@"mixed RTL", [[[NSAttributedString alloc] initWithString:@"AאבB"
            attributes:@{NSFontAttributeName:font}] autorelease]);

        puts("PASS individual glyph locations: positive/negative tracking, mixed runs and RTL");
    }
    return 0;
}
