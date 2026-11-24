#include "../coregraphics-sdk/CGRectEquality/RectCases.h"
#include <stdio.h>

int main(void) {
    for (size_t i = 0; i < OrielRectEqualityCaseCount(); ++i) {
        bool actual = CGRectEqualToRect(OrielRectEqualityLHS(i), OrielRectEqualityRHS(i));
        if (actual != OrielRectEqualityExpected(i)) {
            fprintf(stderr, "CGRECT C EQUALITY FAIL %s: %d expected %d\n",
                OrielRectEqualityName(i), actual, OrielRectEqualityExpected(i));
            return 1;
        }
    }
    puts("CGRECT C EQUALITY PASS");
    return 0;
}
