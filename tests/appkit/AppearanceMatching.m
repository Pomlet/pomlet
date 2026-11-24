#import <AppKit/AppKit.h>
#include <stdio.h>
#include <stdlib.h>

static void check(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "APPEARANCE MATCHING FAIL %s\n", message);
        exit(39);
    }
}

int main(void) {
    @autoreleasepool {
        NSAppearance *light = [NSAppearance appearanceNamed:NSAppearanceNameAqua];
        NSAppearance *dark = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
        check([light bestMatchFromAppearancesWithNames:@[NSAppearanceNameDarkAqua]] == nil,
              "light appearance does not satisfy a dark-only query");
        check([[dark bestMatchFromAppearancesWithNames:@[NSAppearanceNameDarkAqua]]
            isEqualToString:NSAppearanceNameDarkAqua], "dark appearance satisfies a dark-only query");
        for (NSArray *names in @[@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua],
                                  @[NSAppearanceNameDarkAqua, NSAppearanceNameAqua]]) {
            check([[light bestMatchFromAppearancesWithNames:names] isEqualToString:NSAppearanceNameAqua],
                  "light result is independent of candidate order");
            check([[dark bestMatchFromAppearancesWithNames:names] isEqualToString:NSAppearanceNameDarkAqua],
                  "dark result is independent of candidate order");
        }
        check([light bestMatchFromAppearancesWithNames:@[]] == nil, "empty query has no match");
        puts("APPEARANCE MATCHING PASS dark-only queries, exact matches and candidate order");
    }
    return 0;
}
