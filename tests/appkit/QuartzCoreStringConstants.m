#import <QuartzCore/QuartzCore.h>
#include <stdio.h>

// Core Animation's string constants hold the short names macOS 27.2.1 reports, so code that
// passes the literal, such as +[CAMediaTimingFunction functionWithName:@"easeOut"], works too.
int main(void) {
    @autoreleasepool {
        struct { NSString *constant; NSString *value; } cases[] = {
            {kCAMediaTimingFunctionLinear, @"linear"},
            {kCAMediaTimingFunctionEaseIn, @"easeIn"},
            {kCAMediaTimingFunctionEaseOut, @"easeOut"},
            {kCAMediaTimingFunctionEaseInEaseOut, @"easeInEaseOut"},
            {kCAMediaTimingFunctionDefault, @"default"},
            {kCATransactionAnimationDuration, @"animationDuration"},
            {kCATransactionAnimationTimingFunction, @"animationTimingFunction"},
            {kCATransactionCompletionBlock, @"completionBlock"},
            {kCATransactionDisableActions, @"disableActions"},
            {kCAValueFunctionRotateX, @"rotateX"},
            {kCAValueFunctionRotateY, @"rotateY"},
            {kCAValueFunctionRotateZ, @"rotateZ"},
            {kCAValueFunctionScale, @"scale"},
            {kCAValueFunctionScaleX, @"scaleX"},
            {kCAValueFunctionScaleY, @"scaleY"},
            {kCAValueFunctionScaleZ, @"scaleZ"},
            {kCAValueFunctionTranslate, @"translate"},
            {kCAValueFunctionTranslateX, @"translateX"},
            {kCAValueFunctionTranslateY, @"translateY"},
            {kCAValueFunctionTranslateZ, @"translateZ"},
        };
        int failures = 0;

        for (size_t i = 0; i < sizeof cases / sizeof cases[0]; i++) {
            if (![cases[i].constant isEqualToString:cases[i].value]) {
                fprintf(stderr, "CA CONSTANTS FAIL %s is %s\n", cases[i].value.UTF8String,
                        cases[i].constant.UTF8String);
                failures++;
            }
        }

        float point[2];

        [[CAMediaTimingFunction functionWithName:@"easeOut"] getControlPointAtIndex:2 values:point];
        if (point[0] != 0.58f || point[1] != 1) {
            fprintf(stderr, "CA CONSTANTS FAIL easeOut control point %g,%g\n", point[0], point[1]);
            failures++;
        }

        if ([CAValueFunction functionWithName:@"rotateZ"] == nil) {
            fprintf(stderr, "CA CONSTANTS FAIL no rotateZ value function\n");
            failures++;
        }

        if (failures)
            return 1;
        puts("CA CONSTANTS PASS");
    }
    return 0;
}
