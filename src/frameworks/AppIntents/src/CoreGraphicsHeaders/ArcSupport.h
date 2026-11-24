#ifndef ORIEL_COREGRAPHICS_ARC_SUPPORT_H
#define ORIEL_COREGRAPHICS_ARC_SUPPORT_H

#include <CoreGraphics/CGPath.h>

/* The SDK's Swift importer hides CGPathAddArc in favor of its overlay. */
static inline void OrielCGPathAddArc(CGMutablePathRef path,
    const CGAffineTransform *transform, CGPoint center, CGFloat radius,
    CGFloat startAngle, CGFloat endAngle, bool clockwise) {
    CGPathAddArc(path, transform, center.x, center.y, radius,
        startAngle, endAngle, clockwise);
}

#endif
