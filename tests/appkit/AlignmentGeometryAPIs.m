#import <AppKit/AppKit.h>
#include <assert.h>
#include <math.h>
#include <stdio.h>

@interface InsetsView : NSView {
@public BOOL flipped;
}
@end
@implementation InsetsView
- (BOOL)isFlipped { return flipped; }
- (NSEdgeInsets)alignmentRectInsets { return NSEdgeInsetsMake(3,5,7,11); }
@end

static void equalRect(NSRect actual, NSRect expected) {
    assert(NSEqualRects(actual, expected));
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSView *plain = [[NSView alloc] initWithFrame:NSZeroRect];
        if (![plain respondsToSelector:@selector(alignmentRectInsets)] ||
            ![plain respondsToSelector:@selector(alignmentRectForFrame:)] ||
            ![plain respondsToSelector:@selector(frameForAlignmentRect:)]) {
            puts("FAIL missing public NSView alignment methods");
            return 21;
        }
        NSEdgeInsets zero = plain.alignmentRectInsets;
        assert(zero.top == 0 && zero.left == 0 && zero.bottom == 0 && zero.right == 0);
        NSRect positive = NSMakeRect(17,23,100,70);
        equalRect([plain alignmentRectForFrame:positive], positive);
        equalRect([plain frameForAlignmentRect:positive], positive);
        [plain release];

        unsigned geometryChecks = 0;
        for (unsigned ownFlip = 0; ownFlip < 2; ++ownFlip) {
            for (int parentFlip = -1; parentFlip <= 1; ++parentFlip) {
                InsetsView *view = [[InsetsView alloc] initWithFrame:NSZeroRect];
                InsetsView *parent = [[InsetsView alloc] initWithFrame:NSMakeRect(0,0,300,200)];
                view->flipped = ownFlip; parent->flipped = parentFlip == 1;
                if (parentFlip >= 0) [parent addSubview:view];
                BOOL flippedParent = parentFlip == 1;
                NSRect aligned = NSMakeRect(22, flippedParent ? 26 : 30, 84,60);
                equalRect([view alignmentRectForFrame:positive], aligned);
                equalRect([view frameForAlignmentRect:aligned], positive);
                equalRect([view alignmentRectForFrame:NSMakeRect(17,23,0,0)], NSMakeRect(14,flippedParent ? 21 : 25,0,0));
                equalRect([view alignmentRectForFrame:NSMakeRect(17,23,8,4)], NSMakeRect(18,flippedParent ? 23 : 27,0,0));
                equalRect([view frameForAlignmentRect:NSMakeRect(17,23,0,0)], NSMakeRect(12,flippedParent ? 20 : 16,16,10));
                ++geometryChecks;
                [view removeFromSuperview]; [view release]; [parent release];
            }
        }
        printf("PASS public alignment geometry=%u\n", geometryChecks);
        fflush(stdout);
    }
    return 0;
}
