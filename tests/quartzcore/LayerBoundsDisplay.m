#import <QuartzCore/QuartzCore.h>
#include <assert.h>
#include <stdio.h>

int main(void) { @autoreleasepool {
    CALayer *layer = [CALayer layer];
    assert(!layer.needsDisplayOnBoundsChange);
    layer.bounds = CGRectMake(0, 0, 20, 20);
    [layer displayIfNeeded];
    assert(!layer.needsDisplay);
    layer.needsDisplayOnBoundsChange = YES;
    assert(!layer.needsDisplay);
    layer.bounds = layer.bounds;
    assert(!layer.needsDisplay);
    layer.bounds = CGRectMake(0, 0, 30, 20);
    printf("bounds size change dirty=%d\n", layer.needsDisplay);
    assert(layer.needsDisplay);
    [layer displayIfNeeded];
    assert(!layer.needsDisplay);
    layer.bounds = CGRectMake(2, 3, 30, 20);
    printf("bounds origin change dirty=%d\n", layer.needsDisplay);
    assert(layer.needsDisplay);
    [layer displayIfNeeded];
    layer.needsDisplayOnBoundsChange = NO;
    layer.bounds = CGRectMake(0, 0, 40, 30);
    assert(!layer.needsDisplay);
    puts("PASS opt-in bounds redraw, unchanged bounds and disabling redraw");
} }
