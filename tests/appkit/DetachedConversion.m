#import <AppKit/AppKit.h>
#include <assert.h>
#include <math.h>
#include <stdio.h>

@interface FlippedView : NSView
@end
@implementation FlippedView
- (BOOL)isFlipped { return YES; }
@end

static void closeValue(CGFloat actual, CGFloat expected) { assert(fabs(actual - expected) < 0.000001); }
static void check(NSView *view, const CGFloat expected[16]) {
    assert([view window] == nil);
    NSPoint point = NSMakePoint(50, 50);
    NSPoint from = [view convertPoint:point fromView:nil], to = [view convertPoint:point toView:nil];
    NSSize size = NSMakeSize(10, 12);
    NSSize fromSize = [view convertSize:size fromView:nil], toSize = [view convertSize:size toView:nil];
    NSRect rect = NSMakeRect(50, 50, 10, 12);
    NSRect fromRect = [view convertRect:rect fromView:nil], toRect = [view convertRect:rect toView:nil];
    const CGFloat actual[] = {from.x, from.y, to.x, to.y, fromSize.width, fromSize.height, toSize.width, toSize.height,
        fromRect.origin.x, fromRect.origin.y, fromRect.size.width, fromRect.size.height,
        toRect.origin.x, toRect.origin.y, toRect.size.width, toRect.size.height};
    for (size_t i = 0; i < 16; i++) closeValue(actual[i], expected[i]);
}
static void checkSignedSizes(NSView *view, CGFloat fromScale, CGFloat toScale) {
    const NSSize sizes[] = {{-1,-1},{-10,12},{10,-12},{0,12},{10,0}};
    for (size_t i = 0; i < 5; i++) {
        NSSize from = [view convertSize:sizes[i] fromView:nil], to = [view convertSize:sizes[i] toView:nil];
        closeValue(from.width, fabs(sizes[i].width) * fromScale);
        closeValue(from.height, fabs(sizes[i].height) * fromScale);
        closeValue(to.width, fabs(sizes[i].width) * toScale);
        closeValue(to.height, fabs(sizes[i].height) * toScale);
    }
}
int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    NSView *plain = [[NSView alloc] initWithFrame:NSMakeRect(10,20,100,80)];
    const CGFloat plainExpected[] = {40,30,60,70,10,12,10,12,40,30,10,12,60,70,10,12};
    check(plain, plainExpected);
    [plain setBounds:NSMakeRect(5,7,50,40)];
    const CGFloat scaledExpected[] = {25,22,100,106,5,6,20,24,25,22,5,6,100,106,20,24};
    check(plain, scaledExpected); checkSignedSizes(plain, 0.5, 2);

    NSView *flipped = [[FlippedView alloc] initWithFrame:NSMakeRect(10,20,100,80)];
    const CGFloat flippedExpected[] = {40,50,60,50,10,12,10,12,40,38,10,12,60,38,10,12};
    check(flipped, flippedExpected); checkSignedSizes(flipped, 1, 1);
    NSView *child = [[NSView alloc] initWithFrame:NSMakeRect(3,4,20,30)];
    [flipped addSubview:child];
    const CGFloat childExpected[] = {37,-16,63,116,10,12,10,12,37,-16,10,12,63,116,10,12};
    check(child, childExpected);
    NSPoint local = NSMakePoint(7,9), parent = [child convertPoint:local toView:flipped];
    NSPoint roundtrip = [child convertPoint:parent fromView:flipped];
    closeValue(roundtrip.x, local.x); closeValue(roundtrip.y, local.y);

    NSView *ancestor = [[NSView alloc] initWithFrame:NSMakeRect(40,30,300,200)];
    NSView *middle = [[NSView alloc] initWithFrame:NSMakeRect(10,20,100,80)];
    NSView *nested = [[NSView alloc] initWithFrame:NSMakeRect(3,4,20,30)];
    [ancestor addSubview:middle]; [middle addSubview:nested];
    const CGFloat nestedExpected[] = {-3,-4,103,104,10,12,10,12,-3,-4,10,12,103,104,10,12};
    check(nested, nestedExpected);

    [nested release]; [middle release]; [ancestor release];
    [child release]; [flipped release]; [plain release]; [pool drain];
    puts("APPKIT DETACHED CONVERSION PASS");
    return 0;
}
