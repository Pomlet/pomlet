#ifndef ORIEL_RECT_EQUALITY_CASES_H
#define ORIEL_RECT_EQUALITY_CASES_H

#include <CoreGraphics/CGGeometry.h>
#include <math.h>
#include <stddef.h>

struct OrielRectEqualityCase {
    const char * _Nonnull name;
    CGRect lhs;
    CGRect rhs;
    bool expected;
};

#define ORIEL_RECT(x, y, width, height) {{x, y}, {width, height}}
#define ORIEL_BASE_RECT ORIEL_RECT(1, 2, 3, 4)
#define ORIEL_NULL_RECT ORIEL_RECT(INFINITY, INFINITY, 0, 0)

/* Expected equality results recorded on native CoreGraphics, not inferred from
 * the implementation under test. Swift and C probes share this case table. */
static const struct OrielRectEqualityCase OrielRectEqualityCases[] = {
    {"equal", ORIEL_BASE_RECT, ORIEL_BASE_RECT, true},
    {"x", ORIEL_BASE_RECT, ORIEL_RECT(2, 2, 3, 4), false},
    {"y", ORIEL_BASE_RECT, ORIEL_RECT(1, 3, 3, 4), false},
    {"width", ORIEL_BASE_RECT, ORIEL_RECT(1, 2, 4, 4), false},
    {"height", ORIEL_BASE_RECT, ORIEL_RECT(1, 2, 3, 5), false},
    {"negative-width", ORIEL_BASE_RECT, ORIEL_RECT(4, 2, -3, 4), true},
    {"negative-height", ORIEL_BASE_RECT, ORIEL_RECT(1, 6, 3, -4), true},
    {"negative-both", ORIEL_BASE_RECT, ORIEL_RECT(4, 6, -3, -4), true},
    {"different-empty", ORIEL_RECT(0, 0, 0, 0), ORIEL_RECT(8, 9, 0, 0), false},
    {"signed-zero", ORIEL_RECT(0, 0, 0, 0), ORIEL_RECT(-0.0, -0.0, -0.0, -0.0), true},
    {"nan-origin", ORIEL_RECT(NAN, 0, 1, 1), ORIEL_RECT(NAN, 0, 1, 1), false},
    {"nan-size", ORIEL_RECT(0, 0, NAN, 1), ORIEL_RECT(0, 0, NAN, 1), false},
    {"null", ORIEL_NULL_RECT, ORIEL_NULL_RECT, true},
    {"null-custom-x", ORIEL_NULL_RECT, ORIEL_RECT(INFINITY, -3, 18, 23), true},
    {"null-custom-y", ORIEL_NULL_RECT, ORIEL_RECT(-3, INFINITY, 18, 23), true},
    {"infinite", ORIEL_RECT(-CGFLOAT_MAX / 2, -CGFLOAT_MAX / 2, CGFLOAT_MAX, CGFLOAT_MAX),
                 ORIEL_RECT(-CGFLOAT_MAX / 2, -CGFLOAT_MAX / 2, CGFLOAT_MAX, CGFLOAT_MAX), true},
    {"literal-inf-width", ORIEL_RECT(0, 0, INFINITY, 1), ORIEL_RECT(0, 0, INFINITY, 1), true},
    {"negative-inf-width", ORIEL_RECT(INFINITY, 0, -INFINITY, 1), ORIEL_RECT(INFINITY, 0, -INFINITY, 1), true},
    {"line-standardized", ORIEL_RECT(1, 2, 3, 0), ORIEL_RECT(4, 2, -3, 0), true},
};

#undef ORIEL_RECT
#undef ORIEL_BASE_RECT
#undef ORIEL_NULL_RECT

static inline size_t OrielRectEqualityCaseCount(void) {
    return sizeof(OrielRectEqualityCases) / sizeof(OrielRectEqualityCases[0]);
}
static inline CGRect OrielRectEqualityLHS(size_t index) { return OrielRectEqualityCases[index].lhs; }
static inline CGRect OrielRectEqualityRHS(size_t index) { return OrielRectEqualityCases[index].rhs; }
static inline bool OrielRectEqualityExpected(size_t index) { return OrielRectEqualityCases[index].expected; }
static inline const char * _Nonnull OrielRectEqualityName(size_t index) { return OrielRectEqualityCases[index].name; }

#endif
