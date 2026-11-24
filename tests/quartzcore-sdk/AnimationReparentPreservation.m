#import <QuartzCore/QuartzCore.h>

int main(void) {
    @autoreleasepool {
        CALayer *first = [CALayer layer];
        CALayer *second = [CALayer layer];
        CALayer *child = [CALayer layer];
        [first addSublayer:child];
        CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"opacity"];
        animation.fromValue = @0;
        animation.toValue = @1;
        animation.duration = 10;
        animation.beginTime = CACurrentMediaTime();
        [child addAnimation:animation forKey:@"adopted-opacity"];
        CAAnimation *before = [child animationForKey:@"adopted-opacity"];
        [child removeFromSuperlayer];
        [second addSublayer:child];
        CAAnimation *after = [child animationForKey:@"adopted-opacity"];
        if (before == nil || after == nil || child.superlayer != second ||
            after.duration != before.duration || after.beginTime != before.beginTime ||
            ![child.animationKeys isEqual:@[@"adopted-opacity"]]) {
            fputs("NATIVE ANIMATED REPARENT PRESERVATION FAIL\n", stderr);
            return 21;
        }
        fputs("NATIVE ANIMATED REPARENT KEYS/DURATION/BEGIN PRESERVED PASS\n", stderr);
    }
    return 0;
}
