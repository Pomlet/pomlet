// -hitTest: tests a point against the view's own area. A view outside an
// ancestor's bounds still takes the point when that ancestor's -hitTest: passes it on, as SwiftUI's
// arrangement views do; a plain ancestor still rejects points outside its frame.
// Evidence: the documented -[NSView hitTest:] contract.
#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

@interface FlippedView : NSView
@end
@implementation FlippedView
- (BOOL)isFlipped { return YES; }
@end

@interface PassThroughView : FlippedView
@end
@implementation PassThroughView
- (NSView *)hitTest:(NSPoint)point {
    NSPoint local = [self convertPoint:point fromView:[self superview]];
    for (NSView *view in [[self subviews] reverseObjectEnumerator]) {
        NSView *hit = [view hitTest:local];
        if (hit != nil) return hit;
    }
    return nil;
}
@end

static NSView *host;

// Top-left coordinates in the flipped root, which fills the unflipped host.
static NSView *hit(CGFloat x, CGFloat y) { return [host hitTest:NSMakePoint(x, 300 - y)]; }

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    host = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 400, 300)];
    NSView *root = [[FlippedView alloc] initWithFrame:NSMakeRect(0, 0, 400, 300)];
    [host addSubview:root];

    // An empty arrangement view whose content lies below it.
    NSView *arrangement = [[PassThroughView alloc] initWithFrame:NSMakeRect(50, 50, 0, 0)];
    NSView *button = [[NSView alloc] initWithFrame:NSMakeRect(10, 100, 80, 20)];
    [root addSubview:arrangement];
    [arrangement addSubview:button];
    assert(hit(100, 160) == button);
    assert(hit(100, 190) == root);

    // A plain view outside its plain parent's frame is unreachable.
    NSView *parent = [[NSView alloc] initWithFrame:NSMakeRect(200, 10, 50, 50)];
    NSView *outside = [[NSView alloc] initWithFrame:NSMakeRect(60, 0, 20, 20)];
    [root addSubview:parent];
    [parent addSubview:outside];
    assert(hit(265, 55) == root);

    // Hidden views take no points.
    [button setHidden:YES];
    assert(hit(100, 160) == root);

    printf("hit test own area: passed\n");
    [pool drain];
    return 0;
}
