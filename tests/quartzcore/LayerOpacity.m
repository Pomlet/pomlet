#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    CALayer *layer = [CALayer layer];
    Method getter = class_getInstanceMethod([CALayer class], @selector(opacity));
    Method setter = class_getInstanceMethod([CALayer class], @selector(setOpacity:));
    char *returnType = method_copyReturnType(getter);
    char *argumentType = method_copyArgumentType(setter, 2);

    if (strcmp(returnType, "f") != 0 || strcmp(argumentType, "f") != 0) {
        fprintf(stderr, "OPACITY ABI FAIL getter=%s setter=%s\n", returnType, argumentType);
        return 21;
    }
    free(returnType);
    free(argumentType);

    if (layer.opacity != 1)
        return 22;

    const float values[] = { 0, 0.5, 1 };
    for (NSUInteger index = 0; index < 3; index++) {
        layer.opacity = values[index];
        float direct = layer.opacity;
        double boxed = [[layer valueForKey:@"opacity"] doubleValue];
        fprintf(stderr, "OPACITY direct=%g boxed=%g\n", direct, boxed);

        if (direct != values[index] || boxed != values[index])
            return 23;
    }

    [layer setValue:@0.5 forKey:@"opacity"];
    if (layer.opacity != 0.5)
        return 24;

    [pool drain];
    fprintf(stderr, "LAYER OPACITY PASS\n");
    return 0;
}
