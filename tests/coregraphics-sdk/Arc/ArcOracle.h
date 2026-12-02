#include <CoreGraphics/CoreGraphics.h>
#include <stdbool.h>
void PomletArcSeed(CGMutablePathRef path);
bool PomletArcCheck(CGPathRef path, CGPoint center, CGFloat radius,
                   CGFloat start, CGFloat end, bool clockwise,
                   CGAffineTransform transform, bool seeded);
