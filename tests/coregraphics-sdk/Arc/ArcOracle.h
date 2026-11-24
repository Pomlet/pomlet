#include <CoreGraphics/CoreGraphics.h>
#include <stdbool.h>
void OrielArcSeed(CGMutablePathRef path);
bool OrielArcCheck(CGPathRef path, CGPoint center, CGFloat radius,
                   CGFloat start, CGFloat end, bool clockwise,
                   CGAffineTransform transform, bool seeded);
