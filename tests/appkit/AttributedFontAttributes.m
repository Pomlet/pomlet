#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

static BOOL raisesRange(NSAttributedString *text, NSRange range, BOOL ruler) {
    @try {
        if (ruler)
            [text rulerAttributesInRange:range];
        else
            [text fontAttributesInRange:range];
    } @catch (NSException *exception) {
        return [exception.name isEqualToString:NSRangeException];
    }
    return NO;
}

int main(void) {
    @autoreleasepool {
        NSMutableAttributedString *text = [[NSMutableAttributedString alloc] initWithString:@"ab cd"];
        NSFont *font = [NSFont systemFontOfSize:17];
        NSMutableParagraphStyle *style = [[NSMutableParagraphStyle alloc] init];
        [style setAlignment:NSTextAlignmentCenter];
        [text addAttribute:NSFontAttributeName value:font range:NSMakeRange(0, 2)];
        [text addAttribute:NSForegroundColorAttributeName value:[NSColor redColor] range:NSMakeRange(0, 5)];
        [text addAttribute:NSUnderlineStyleAttributeName value:@(NSUnderlineStyleSingle) range:NSMakeRange(3, 2)];
        [text addAttribute:NSParagraphStyleAttributeName value:style range:NSMakeRange(0, 5)];
        [text addAttribute:NSLinkAttributeName value:@"https://example.com" range:NSMakeRange(1, 1)];

        NSDictionary *first = [text fontAttributesInRange:NSMakeRange(0, 5)];
        assert(first.count == 2);
        assert([first[NSFontAttributeName] isEqual:font]);
        assert([first[NSForegroundColorAttributeName] isEqual:[NSColor redColor]]);
        assert(first[NSParagraphStyleAttributeName] == nil);

        NSDictionary *later = [text fontAttributesInRange:NSMakeRange(3, 1)];
        assert(later[NSFontAttributeName] == nil);
        assert([later[NSUnderlineStyleAttributeName] isEqual:@(NSUnderlineStyleSingle)]);

        NSDictionary *ruler = [text rulerAttributesInRange:NSMakeRange(2, 3)];
        assert(ruler.count == 1 && [ruler[NSParagraphStyleAttributeName] isEqual:style]);

        assert([text fontAttributesInRange:NSMakeRange(5, 0)].count == 0);
        assert(raisesRange(text, NSMakeRange(6, 0), NO));
        assert(raisesRange(text, NSMakeRange(2, 4), NO));
        assert(raisesRange(text, NSMakeRange(1, NSUIntegerMax), YES));

        [style release];
        [text release];
    }
    puts("ATTRIBUTED FONT ATTRIBUTES PASS first character, paragraph style excluded, range checks");
}
