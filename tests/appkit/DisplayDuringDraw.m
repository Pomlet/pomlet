#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

// A view that displays itself again from its own drawing is drawn once, not recursively.
@interface RedisplayingView : NSView
@property BOOL updatesLayer;
@property NSUInteger draws;
@end
@implementation RedisplayingView
- (BOOL)wantsUpdateLayer { return self.updatesLayer; }
- (void)redisplay {
    self.draws++;
    assert(self.draws < 4);
    [self setNeedsDisplay:YES];
    [self displayIfNeeded];
    [self display];
}
- (void)updateLayer { [self redisplay]; }
- (void)drawRect:(NSRect)rect { [self redisplay]; }
@end

static void checkRedisplay(BOOL updatesLayer) {
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 100, 100)
                                                   styleMask:NSWindowStyleMaskBorderless
                                                     backing:NSBackingStoreBuffered
                                                       defer:NO];
    RedisplayingView *view = [[RedisplayingView alloc] initWithFrame:NSMakeRect(10, 10, 40, 40)];
    view.updatesLayer = updatesLayer;
    view.wantsLayer = updatesLayer;
    [window.contentView addSubview:view];

    [view display];
    assert(view.draws == 1);

    view.draws = 0;
    [view setNeedsDisplay:YES];
    [view displayIfNeeded];
    assert(view.draws == 1);

    [view release];
    [window release];
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    [NSApplication sharedApplication];
    checkRedisplay(NO);
    checkRedisplay(YES);
    puts("PASS");
    [pool release];
    return 0;
}
