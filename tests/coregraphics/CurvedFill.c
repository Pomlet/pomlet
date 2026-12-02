#include <CoreGraphics/CoreGraphics.h>
#ifdef POMLET_TEST_VGPATH
#import <Foundation/Foundation.h>
#import <Onyx2D/VGPath.h>
#endif
#include <assert.h>
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#define SIDE 128
#define BYTES (SIDE * SIDE * 4)
static CGMutablePathRef path;
static int dense;
static CGPoint current;

static void move(double x, double y) {
    current = CGPointMake(x, y);
    CGPathMoveToPoint(path, NULL, x, y);
}
static void cubic(double x1, double y1, double x2, double y2, double x3, double y3) {
    CGPoint p0 = current;
    if (!dense) {
        CGPathAddCurveToPoint(path, NULL, x1, y1, x2, y2, x3, y3);
    } else {
        for (int i = 1; i <= dense; i++) {
            double t = (double)i / dense, u = 1 - t;
            CGPathAddLineToPoint(path, NULL,
                u*u*u*p0.x + 3*u*u*t*x1 + 3*u*t*t*x2 + t*t*t*x3,
                u*u*u*p0.y + 3*u*u*t*y1 + 3*u*t*t*y2 + t*t*t*y3);
        }
    }
    current = CGPointMake(x3, y3);
}
static CGPathRef shape(int kind, int segments) {
    dense = segments;
    path = CGPathCreateMutable();
    switch (kind) {
    case 0: // Small symbol-like closed shape.
        move(12, 10); cubic(12, 6, 18, 6, 18, 10);
        cubic(18, 12, 16, 13, 16, 16);
        cubic(16, 19, 14, 19, 14, 16);
        cubic(14, 13, 12, 12, 12, 10);
        CGPathCloseSubpath(path); break;
    case 1: // Loop with coincident endpoints, implicitly closed.
        move(8, 8); cubic(45, 60, -25, 60, 8, 8); break;
    case 2: // Collinear reversal, followed by off-axis edge.
        move(5, 12); cubic(60, 12, -30, 12, 16, 12);
        CGPathAddLineToPoint(path, NULL, 12, 28); break;
    case 3: // Cusp and repeated endpoint controls.
        move(8, 8); cubic(32, 48, -16, 48, 8, 8);
        cubic(8, 8, 28, 4, 28, 4);
        cubic(28, 4, 28, 4, 8, 8); break;
    case 4: // Even-odd hole and implicit close at a move.
        move(2, 12); cubic(2, -3, 30, -3, 30, 12);
        cubic(30, 35, 2, 35, 2, 12);
        move(9, 12); cubic(9, 6, 22, 6, 22, 12);
        cubic(22, 23, 9, 23, 9, 12); break;
    case 5: // Quadratic comparison uses its exact cubic equivalent.
        move(2, 4);
        if (!segments) CGPathAddQuadCurveToPoint(path, NULL, 15, 44, 28, 4);
        else cubic(2.0/3 + 10, 4.0/3 + 88.0/3,
                   28.0/3 + 10, 4.0/3 + 88.0/3, 28, 4);
        break;
    }
    return path;
}
static void render(uint8_t *pixels, CGPathRef p, CGAffineTransform transform, int evenOdd) {
    memset(pixels, 0, BYTES);
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CGContextRef c = CGBitmapContextCreate(pixels, SIDE, SIDE, 8, SIDE*4, rgb,
            kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    assert(c);
    CGContextSetRGBFillColor(c, 1, 1, 1, 1);
    CGContextConcatCTM(c, transform);
    CGContextAddPath(c, p);
    if (evenOdd) CGContextEOFillPath(c); else CGContextFillPath(c);
    CGContextRelease(c);
    CGColorSpaceRelease(rgb);
}
static void renderStrokeControl(uint8_t *pixels, CGPathRef p, int combined) {
    memset(pixels, 0, BYTES);
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CGContextRef c = CGBitmapContextCreate(pixels, SIDE, SIDE, 8, SIDE*4, rgb,
            kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    assert(c);
    CGContextTranslateCTM(c, 30.37, 20.19);
    CGContextScaleCTM(c, 2.1, 1.6);
    CGContextSetRGBFillColor(c, 1, 1, 1, 1);
    CGContextSetRGBStrokeColor(c, 0.2, 0.7, 0.4, 1);
    CGContextSetLineWidth(c, 2.3);
    CGContextSetLineCap(c, kCGLineCapRound);
    CGContextSetLineJoin(c, kCGLineJoinRound);
    CGFloat dash[] = {2, 1.3};
    CGContextSetLineDash(c, 0.7, dash, 2);
    CGContextAddPath(c, p);
    if (combined == 2) {
        CGContextStrokePath(c);
    } else if (combined) {
        CGContextDrawPath(c, kCGPathFillStroke);
    } else {
        CGContextFillPath(c);
        CGContextAddPath(c, p);
        CGContextStrokePath(c);
    }
    CGContextRelease(c);
    CGColorSpaceRelease(rgb);
}
static void lifecycleControls(void) {
    uint8_t actual[BYTES], expected[BYTES];
    for (int kind = 0; kind < 6; kind++) {
        CGPathRef p = shape(kind, 0);
        renderStrokeControl(actual, p, 1);
        renderStrokeControl(expected, p, 0);
        assert(memcmp(actual, expected, BYTES) == 0);
        renderStrokeControl(actual, p, 2);
        uint64_t hash = UINT64_C(14695981039346656037);
        for (size_t i = 0; i < BYTES; i++) {
            hash ^= actual[i];
            hash *= UINT64_C(1099511628211);
        }
        printf("STROKE kind=%d rgbaFNV1a=%016llx\n", kind, (unsigned long long)hash);
        CGPathRelease(p);
    }
    // A large finite curve is clipped to a small bitmap; flattening remains
    // bounded to the legacy maximum of 256 intervals.
    path = CGPathCreateMutable(); dense = 0;
    move(0, 0); cubic(0, 10000, 10000, 10000, 10000, 0);
    CGPathRef large = path;
    render(actual, large, CGAffineTransformIdentity, 0);
    unsigned coverage = 0;
    for (size_t i = 3; i < BYTES; i += 4) coverage += actual[i];
    assert(coverage > 0);
    CGPathRelease(large);
    // Degenerate curves and explicit empty closes add no fill coverage.
    path = CGPathCreateMutable(); dense = 0;
    move(10, 10); cubic(10, 10, 10, 10, 10, 10);
    CGPathCloseSubpath(path); move(30, 30); CGPathCloseSubpath(path);
    render(actual, path, CGAffineTransformIdentity, 0);
    for (size_t i = 0; i < BYTES; i++) assert(actual[i] == 0);
    CGPathRelease(path);
    puts("PASS CurvedFill lifecycle 8 cases");
}
static double cpuSeconds(void) {
    struct timespec ts;
    clock_gettime(CLOCK_PROCESS_CPUTIME_ID, &ts);
    return ts.tv_sec + ts.tv_nsec * 1e-9;
}
static void benchmark(int iterations) {
    uint8_t pixels[BYTES] = {0};
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CGContextRef c = CGBitmapContextCreate(pixels, SIDE, SIDE, 8, SIDE*4, rgb,
            kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    assert(c);
    CGContextSetRGBFillColor(c, 1, 1, 1, 1);
    for (int rebuild = 0; rebuild < 2; rebuild++) {
        CGPathRef p = shape(0, 0);
        double begin = cpuSeconds();
        for (int i = 0; i < iterations; i++) {
            if (rebuild) {
                CGPathRelease(p);
                p = shape(0, 0);
            }
            CGContextAddPath(c, p);
            CGContextFillPath(c);
        }
        double elapsed = cpuSeconds() - begin;
        uint64_t alpha = 0;
        for (size_t offset = 3; offset < BYTES; offset += 4) alpha += pixels[offset];
        assert(alpha > 0);
        printf("BENCH %s iterations=%d cpuSeconds=%.6f alpha=%llu\n",
                rebuild ? "rebuild-CGPath" : "reuse-CGPath", iterations, elapsed,
                (unsigned long long)alpha);
        CGPathRelease(p);
    }
#ifdef POMLET_TEST_VGPATH
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    CGPathRef p = shape(0, 0);
    VGPath *vg = [[VGPath alloc] initWithKGPath:(O2Path *)p];
    // Include the existing public query cache before the repeated-fill control.
    VGPathTessellateIfNeeded(vg);
    double begin = cpuSeconds();
    for (int i = 0; i < iterations; i++) {
        O2RasterizerClear((O2Context_builtin *)c);
        VGPathFill(vg, O2AffineTransformIdentity, (O2Context_builtin *)c);
    }
    printf("BENCH reuse-VGPath iterations=%d cpuSeconds=%.6f\n", iterations, cpuSeconds()-begin);
    O2RasterizerClear((O2Context_builtin *)c);
    [vg release];
    CGPathRelease(p);
    [pool drain];
#endif
    CGContextRelease(c);
    CGColorSpaceRelease(rgb);
}
int main(int argc, char **argv) {
    uint8_t actual[BYTES], expected[BYTES];
    for (int kind = 0; kind < 6; kind++) {
        CGPathRef p = shape(kind, 0), reference = shape(kind, 4096);
        for (int t = 0; t < 4; t++) {
            CGAffineTransform tr = CGAffineTransformMakeTranslation(30.37, 20.19);
            if (t == 1) tr = CGAffineTransformScale(tr, 2.1, 1.6);
            if (t == 2) tr = CGAffineTransformRotate(tr, 0.47);
            if (t == 3) tr = CGAffineTransformMake(-1.7, 0.3, 0.45, 1.2, 85.71, 18.13);
            render(actual, p, tr, kind == 4);
            render(expected, reference, tr, kind == 4);
            unsigned max = 0, changed = 0, foreground = 0;
            uint64_t sum = 0, coverage = 0, expectedCoverage = 0;
            for (unsigned i = 3; i < BYTES; i += 4) {
                unsigned delta = abs((int)actual[i] - expected[i]);
                if (delta > max) max = delta;
                if (delta) changed++;
                sum += delta;
                coverage += actual[i];
                expectedCoverage += expected[i];
                foreground += actual[i] != 0 || expected[i] != 0;
            }
            printf("kind=%d transform=%d max=%u changed=%u mean=%.5f foregroundMAE=%.5f relativeAlphaError=%.5f coverage=%llu\n",
                    kind, t, max, changed, (double)sum/(SIDE*SIDE), (double)sum/foreground,
                    (double)sum/expectedCoverage, (unsigned long long)coverage);
            assert(coverage > 0 && expectedCoverage > 0);
            // Native curve and polygon antialiasing differ most for tiny shapes.
            assert((double)sum / expectedCoverage < 0.05);
            assert((double)sum/(SIDE*SIDE) < 0.75);
        }
        CGPathRelease(p); CGPathRelease(reference);
    }
    lifecycleControls();
    if (argc == 3 && strcmp(argv[1], "--benchmark") == 0) {
        int iterations = atoi(argv[2]);
        assert(iterations > 0 && iterations <= 1000000);
        benchmark(iterations);
    }
    puts("PASS CurvedFill 24 cases");
    return 0;
}
