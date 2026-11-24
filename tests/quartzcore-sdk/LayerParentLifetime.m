#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#include <assert.h>

static unsigned parentDeallocations;
@interface TrackingParent : CALayer
@end
@implementation TrackingParent
- (void)dealloc {
    ++parentDeallocations;
    fprintf(stderr, "PARENT DEALLOCATIONS=%u\n", parentDeallocations);
    [super dealloc];
}
@end

int main(void) {
    @autoreleasepool {
        CALayer *child = [[CALayer alloc] init];
        @autoreleasepool {
            CALayer *parent = [[TrackingParent alloc] init];
            [parent addSublayer:child];
            assert(child.superlayer == parent);
            [CATransaction flush];
            [parent release];
            [CATransaction flush];
        }
        [CATransaction flush];
        fprintf(stderr, "PARENT RELEASE childParent=%p deallocated=%u\n", child.superlayer, parentDeallocations);
        assert(child.superlayer == nil);
        [child release];

        CALayer *parent = [[CALayer alloc] init];
        CALayer *removed = [[CALayer alloc] init];
        CALayer *kept = [[CALayer alloc] init];
        CALayer *added = [[CALayer alloc] init];
        parent.sublayers = @[removed, kept];
        assert(removed.superlayer == parent && kept.superlayer == parent);
        parent.sublayers = @[kept, added];
        fprintf(stderr, "REPLACEMENT removedParent=%p kept=%d added=%d\n",
                removed.superlayer, kept.superlayer == parent, added.superlayer == parent);
        assert(removed.superlayer == nil);
        assert(kept.superlayer == parent && added.superlayer == parent);
        assert(parent.sublayers.count == 2);
        parent.sublayers = nil;
        assert(kept.superlayer == nil && added.superlayer == nil);
        [parent release];
        [removed release];
        [kept release];
        [added release];
        fprintf(stderr, "LAYER PARENT LIFETIME PASS\n");
    }
    return 0;
}
