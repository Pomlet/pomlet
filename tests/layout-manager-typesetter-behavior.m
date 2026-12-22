// Copyright (C) 2026 Lubos Dolezel
//
// -[NSLayoutManager typesetterBehavior] (NSLayoutManager.h): the layout manager's typesetting behavior,
// a read-write NSTypesetterBehavior. The header also defines the enum there, with
// NSTypesetterLatestBehavior = -1 and NSTypesetterBehavior_10_4 = 4.
// Checks: the constants have the header's values, a value set on the layout manager reads back and
// is the typesetter's, and a new typesetter starts at +defaultTypesetterBehavior. On master the
// layout manager doesn't respond to the selectors.
// No display needed.
#import <AppKit/AppKit.h>
#include <stdio.h>

static int failures;
#define CHECK(c) do { if (!(c)) { printf("FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

int main(void)
{
    @autoreleasepool {
        CHECK(NSTypesetterLatestBehavior == -1);
        CHECK(NSTypesetterOriginalBehavior == 0);
        CHECK(NSTypesetterBehavior_10_4 == 4);

        NSLayoutManager *lm = [[NSLayoutManager alloc] init];
        CHECK([lm respondsToSelector:@selector(setTypesetterBehavior:)]);
        CHECK([[lm typesetter] typesetterBehavior] == [NSTypesetter defaultTypesetterBehavior]);
        CHECK([lm typesetterBehavior] == [[lm typesetter] typesetterBehavior]);

        [lm setTypesetterBehavior:NSTypesetterBehavior_10_3];
        CHECK([lm typesetterBehavior] == NSTypesetterBehavior_10_3);
        CHECK([[lm typesetter] typesetterBehavior] == NSTypesetterBehavior_10_3);
    }
    if (failures == 0)
        printf("PASS\n");
    return failures != 0;
}
