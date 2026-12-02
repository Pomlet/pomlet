#ifndef POMLET_RECT_EQUALITY_CASES_H
#define POMLET_RECT_EQUALITY_CASES_H

#include <CoreGraphics/CGGeometry.h>
#include <math.h>
#include <stddef.h>

struct PomletRectEqualityCase {
    const char * _Nonnull name;
    CGRect lhs;
    CGRect rhs;
    bool expected;
};

#define POMLET_RECT(x, y, width, height) {{x, y}, {width, height}}
#define POMLET_BASE_RECT POMLET_RECT(1, 2, 3, 4)
#define POMLET_NULL_RECT POMLET_RECT(INFINITY, INFINITY, 0, 0)

/* Expected equality results recorded on native CoreGraphics, not inferred from
 * the implementation under test. Swift and C probes share this case table. */
static const struct PomletRectEqualityCase PomletRectEqualityCases[] = {
    {"equal", POMLET_BASE_RECT, POMLET_BASE_RECT, true},
    {"x", POMLET_BASE_RECT, POMLET_RECT(2, 2, 3, 4), false},
    {"y", POMLET_BASE_RECT, POMLET_RECT(1, 3, 3, 4), false},
    {"width", POMLET_BASE_RECT, POMLET_RECT(1, 2, 4, 4), false},
    {"height", POMLET_BASE_RECT, POMLET_RECT(1, 2, 3, 5), false},
    {"negative-width", POMLET_BASE_RECT, POMLET_RECT(4, 2, -3, 4), true},
    {"negative-height", POMLET_BASE_RECT, POMLET_RECT(1, 6, 3, -4), true},
    {"negative-both", POMLET_BASE_RECT, POMLET_RECT(4, 6, -3, -4), true},
    {"different-empty", POMLET_RECT(0, 0, 0, 0), POMLET_RECT(8, 9, 0, 0), false},
    {"signed-zero", POMLET_RECT(0, 0, 0, 0), POMLET_RECT(-0.0, -0.0, -0.0, -0.0), true},
    {"nan-origin", POMLET_RECT(NAN, 0, 1, 1), POMLET_RECT(NAN, 0, 1, 1), false},
    {"nan-size", POMLET_RECT(0, 0, NAN, 1), POMLET_RECT(0, 0, NAN, 1), false},
    {"null", POMLET_NULL_RECT, POMLET_NULL_RECT, true},
    {"null-custom-x", POMLET_NULL_RECT, POMLET_RECT(INFINITY, -3, 18, 23), true},
    {"null-custom-y", POMLET_NULL_RECT, POMLET_RECT(-3, INFINITY, 18, 23), true},
    {"infinite", POMLET_RECT(-CGFLOAT_MAX / 2, -CGFLOAT_MAX / 2, CGFLOAT_MAX, CGFLOAT_MAX),
                 POMLET_RECT(-CGFLOAT_MAX / 2, -CGFLOAT_MAX / 2, CGFLOAT_MAX, CGFLOAT_MAX), true},
    {"literal-inf-width", POMLET_RECT(0, 0, INFINITY, 1), POMLET_RECT(0, 0, INFINITY, 1), true},
    {"negative-inf-width", POMLET_RECT(INFINITY, 0, -INFINITY, 1), POMLET_RECT(INFINITY, 0, -INFINITY, 1), true},
    {"line-standardized", POMLET_RECT(1, 2, 3, 0), POMLET_RECT(4, 2, -3, 0), true},
};

#undef POMLET_RECT
#undef POMLET_BASE_RECT
#undef POMLET_NULL_RECT

static inline size_t PomletRectEqualityCaseCount(void) {
    return sizeof(PomletRectEqualityCases) / sizeof(PomletRectEqualityCases[0]);
}
static inline CGRect PomletRectEqualityLHS(size_t index) { return PomletRectEqualityCases[index].lhs; }
static inline CGRect PomletRectEqualityRHS(size_t index) { return PomletRectEqualityCases[index].rhs; }
static inline bool PomletRectEqualityExpected(size_t index) { return PomletRectEqualityCases[index].expected; }
static inline const char * _Nonnull PomletRectEqualityName(size_t index) { return PomletRectEqualityCases[index].name; }

#endif
