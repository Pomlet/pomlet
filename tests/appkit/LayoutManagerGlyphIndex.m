#import <AppKit/AppKit.h>
#include <stdio.h>
#include <unistd.h>

// -[NSLayoutManager glyphIndexForCharacterAtIndex:] maps each character of plain text to its
// own glyph, and an index at or past the end to the glyph count plus the overshoot, also with
// no or empty text storage (as observed on macOS 27.2.1).
static BOOL check(NSLayoutManager *manager, NSUInteger limit, const char *label) {
    for (NSUInteger i = 0; i <= limit; i++) {
        NSUInteger glyph = [manager glyphIndexForCharacterAtIndex:i];

        if (glyph != i) {
            fprintf(stderr, "GLYPH INDEX FAIL %s %lu -> %lu\n", label, (unsigned long) i, (unsigned long) glyph);
            return NO;
        }
    }

    return YES;
}

int main(void) {
    @autoreleasepool {
        alarm(30);
        NSTextStorage *storage = [[NSTextStorage alloc] initWithString:@"hello world"];
        NSLayoutManager *manager = [[NSLayoutManager alloc] init];
        NSTextContainer *container = [[NSTextContainer alloc] initWithSize:NSMakeSize(300, 300)];

        [manager addTextContainer:container];
        [storage addLayoutManager:manager];

        if (!check(manager, [storage length] + 3, "text")) return 1;

        if (!check([[NSLayoutManager alloc] init], 5, "no storage")) return 1;

        NSTextStorage *empty = [[NSTextStorage alloc] init];
        NSLayoutManager *emptyManager = [[NSLayoutManager alloc] init];

        [empty addLayoutManager:emptyManager];
        if (!check(emptyManager, 2, "empty")) return 1;

        printf("GLYPH INDEX PASS\n");
    }
    return 0;
}
