#include <CoreGraphics/CoreGraphics.h>
#include <math.h>
#include <stdbool.h>
#include <stdio.h>

struct ArcState {
    CGAffineTransform inverse;
    CGPoint first, previous, last;
    double sweep;
    unsigned elements, curves, lines;
    bool seeded;
};

static void collect(void *info, const CGPathElement *element) {
    struct ArcState *state = info;
    unsigned count = element->type == kCGPathElementAddCurveToPoint ? 3 :
        element->type == kCGPathElementAddQuadCurveToPoint ? 2 :
        element->type == kCGPathElementCloseSubpath ? 0 : 1;
    unsigned index = state->elements++;
    if (!count || (state->seeded && index == 0)) return;

    CGPoint point = CGPointApplyAffineTransform(element->points[count - 1], state->inverse);
    if (!state->curves && (element->type == kCGPathElementMoveToPoint ||
                          element->type == kCGPathElementAddLineToPoint)) {
        state->first = point;
        state->previous = point;
    }
    if (element->type == kCGPathElementAddLineToPoint) state->lines++;

    if (element->type == kCGPathElementAddCurveToPoint) {
        double ax = state->previous.x - 32, ay = state->previous.y - 32;
        double bx = point.x - 32, by = point.y - 32;
        state->sweep += atan2(ax * by - ay * bx, ax * bx + ay * by);
        state->curves++;
    }
    state->previous = point;
    state->last = point;
}

struct ArcCase {
    const char *name;
    double start, end, sweep;
    unsigned curves;
    bool clockwise;
};

int main(void) {
    const double tau = 2 * M_PI;
    // Native preserves directed complete turns, but a reverse-directed exact
    // turn can reduce to a start point. Shifted cases avoid boundary ambiguity.
    struct ArcCase cases[] = {
        {"zero-ccw", 0, 0, 0, 0, false},
        {"zero-cw", 0, 0, 0, 0, true},
        {"full-ccw", 0, tau, tau, 4, false},
        {"full-cw", 0, -tau, -tau, 4, true},
        {"double-ccw", 0, 2 * tau, 2 * tau, 8, false},
        {"double-cw", 0, -2 * tau, -2 * tau, 8, true},
        {"two-half-ccw", 0, 2.5 * tau, 2.5 * tau, 10, false},
        {"two-half-cw", 0, -2.5 * tau, -2.5 * tau, 10, true},
        {"shifted-two-half-cw", 2.5 * tau, 0, -2.5 * tau, 10, true},
        {"reverse-full-ccw", 0, -tau, 0, 0, false},
        {"reverse-full-ccw-shifted", tau, 0, 0, 0, false},
        {"reverse-full-cw-shifted", -tau, 0, 0, 0, true},
        {"reverse-full-cw-quarter", tau / 4, 1.25 * tau, 0, 0, true},
        {"wrapped-ccw", 2.8, -2.8, tau - 5.6, 1, false},
        {"wrapped-cw", -2.8, 2.8, 5.6 - tau, 1, true},
        {"quarter-ccw", 0, M_PI / 2, M_PI / 2, 1, false},
        {"quarter-cw", 0, M_PI / 2, -3 * M_PI / 2, 3, true},
    };
    unsigned failures = 0;

    for (unsigned index = 0; index < sizeof cases / sizeof *cases; index++) {
        for (int seeded = 0; seeded <= 1; seeded++) {
            struct ArcCase test = cases[index];
            CGAffineTransform matrix = seeded ?
                CGAffineTransformMake(.8, .2, -.1, 1.1, 8, 3) : CGAffineTransformIdentity;
            CGMutablePathRef path = CGPathCreateMutable();
            if (seeded) CGPathMoveToPoint(path, NULL, 4, 5);
            CGPathAddArc(path, &matrix, 32, 32, 10, test.start, test.end, test.clockwise);

            struct ArcState state = {
                .inverse = CGAffineTransformInvert(matrix),
                .seeded = seeded,
            };
            CGPathApply(path, &state, collect);
            CGPoint start = CGPointMake(32 + 10 * cos(test.start), 32 + 10 * sin(test.start));
            CGPoint end = CGPointMake(32 + 10 * cos(test.end), 32 + 10 * sin(test.end));
            bool pass = state.elements == test.curves + 1 + seeded &&
                state.curves == test.curves && state.lines == (unsigned)seeded &&
                fabs(state.sweep - test.sweep) < 1e-9 &&
                hypot(state.first.x - start.x, state.first.y - start.y) < 1e-9 &&
                hypot(state.last.x - end.x, state.last.y - end.y) < 1e-9;
            printf("ARC TURNS %s seeded=%d elements=%u curves=%u "
                   "sweep=%.12f expected=%.12f %s\n",
                test.name, seeded, state.elements, state.curves,
                state.sweep, test.sweep, pass ? "PASS" : "FAIL");
            if (!pass) failures++;

            CGPathRelease(path);
        }
    }
    printf("ARC TURNS failures=%u\n", failures);
    return failures != 0;
}
