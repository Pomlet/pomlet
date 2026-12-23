#import <AppKit/AppKit.h>
#include <stdio.h>
#include <unistd.h>

#pragma clang diagnostic ignored "-Wdeprecated-declarations"

// -[NSLayoutManager hyphenationFactor] stores what it is given: 0 by default, values outside
// 0...1 kept, independent of usesDefaultHyphenation (as observed on macOS 27.2.1).
int main(void) {
    @autoreleasepool {
        alarm(30);
        NSLayoutManager *manager = [[NSLayoutManager alloc] init];
        float values[] = {0.5f, 1.0f, 2.0f, -1.0f};

        if ([manager hyphenationFactor] != 0) {
            fprintf(stderr, "HYPHENATION FAIL default %g\n", [manager hyphenationFactor]);
            return 1;
        }

        for (unsigned i = 0; i < sizeof values / sizeof *values; i++) {
            [manager setHyphenationFactor:values[i]];
            if ([manager hyphenationFactor] != values[i] || [manager usesDefaultHyphenation]) {
                fprintf(stderr, "HYPHENATION FAIL set %g got %g\n", values[i], [manager hyphenationFactor]);
                return 1;
            }
        }

        [manager setHyphenationFactor:0];
        [manager setUsesDefaultHyphenation:YES];
        if ([manager hyphenationFactor] != 0) {
            fprintf(stderr, "HYPHENATION FAIL usesDefaultHyphenation changed the factor\n");
            return 1;
        }

        [manager release];
        puts("HYPHENATION PASS");
    }
    return 0;
}
