#include "ArcOracle.h"
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

struct Elements {
    CGPathElementType types[32];
    CGPoint points[96];
    size_t count, pointCount;
    bool overflow;
};

static void collect(void *info, const CGPathElement *element) {
    struct Elements *elements = info;
    size_t count = element->type == kCGPathElementAddCurveToPoint ? 3 :
        element->type == kCGPathElementAddQuadCurveToPoint ? 2 :
        element->type == kCGPathElementCloseSubpath ? 0 : 1;
    if (elements->count >= 32 || elements->pointCount + count > 96) {
        elements->overflow = true;
        return;
    }

    elements->types[elements->count++] = element->type;
    for (size_t i = 0; i < count; ++i) {
        elements->points[elements->pointCount++] = element->points[i];
    }
}

void PomletArcSeed(CGMutablePathRef path) {
    CGPathMoveToPoint(path, NULL, 4, 5);
}

static size_t raster(CGPathRef path, unsigned char *pixels) {
    CGColorSpaceRef color = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixels, 96, 96, 8, 96 * 4, color,
        kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(color);
    if (!context) return 0;

    CGContextSetRGBStrokeColor(context, 1, 1, 1, 1);
    CGContextSetLineWidth(context, 2);
    CGContextAddPath(context, path);
    CGContextStrokePath(context);
    CGContextRelease(context);

    size_t coverage = 0;
    for (size_t i = 3; i < 96 * 96 * 4; i += 4) coverage += pixels[i];
    return coverage;
}

bool PomletArcCheck(CGPathRef path, CGPoint center, CGFloat radius,
                   CGFloat start, CGFloat end, bool clockwise,
                   CGAffineTransform transform, bool seeded) {
    CGMutablePathRef reference = CGPathCreateMutable();
    if (seeded) PomletArcSeed(reference);
    CGPathAddArc(reference, &transform, center.x, center.y, radius, start, end, clockwise);
    struct Elements actual = {0}, expected = {0};
    CGPathApply(path, &actual, collect);
    CGPathApply(reference, &expected, collect);
    bool equal = !actual.overflow && !expected.overflow && expected.count > 0 &&
        actual.count == expected.count && actual.pointCount == expected.pointCount;
    for (size_t i = 0; equal && i < actual.count; ++i) {
        equal = actual.types[i] == expected.types[i];
    }
    for (size_t i = 0; equal && i < actual.pointCount; ++i) {
        equal = fabs(actual.points[i].x - expected.points[i].x) < 1e-10 &&
            fabs(actual.points[i].y - expected.points[i].y) < 1e-10;
    }

    unsigned char actualPixels[96 * 96 * 4] = {0};
    unsigned char expectedPixels[96 * 96 * 4] = {0};
    size_t actualCoverage = raster(path, actualPixels);
    size_t expectedCoverage = raster(reference, expectedPixels);
    equal = equal && expectedCoverage > 0 && actualCoverage == expectedCoverage &&
        memcmp(actualPixels, expectedPixels, sizeof actualPixels) == 0;
    fprintf(stderr, "arc elements=%zu/%zu points=%zu/%zu alpha=%zu/%zu equal=%d\n",
        actual.count, expected.count, actual.pointCount, expected.pointCount,
        actualCoverage, expectedCoverage, equal);
    CGPathRelease(reference);
    return equal;
}
