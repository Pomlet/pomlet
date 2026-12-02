#include "../coregraphics-sdk/CGRectEquality/RectCases.h"
#include <stdio.h>

int main(void) {
    for (size_t i = 0; i < PomletRectEqualityCaseCount(); ++i) {
        bool actual = CGRectEqualToRect(PomletRectEqualityLHS(i), PomletRectEqualityRHS(i));
        if (actual != PomletRectEqualityExpected(i)) {
            fprintf(stderr, "CGRECT C EQUALITY FAIL %s: %d expected %d\n",
                PomletRectEqualityName(i), actual, PomletRectEqualityExpected(i));
            return 1;
        }
    }
    puts("CGRECT C EQUALITY PASS");
    return 0;
}
