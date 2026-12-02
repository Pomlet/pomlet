#import <AppKit/AppKit.h>
#include <assert.h>

static NSMutableArray *events;
static NSView *parentView;
static NSView *childView;
static BOOL expectedPosts = YES;
static NSSize expectedOldSize;

@interface TrackingView : NSView {
    NSView *_dependent;
    BOOL _throwsOrigin;
}
@property(retain) NSView *dependent;
@property BOOL throwsOrigin;
@end

@implementation TrackingView
@synthesize dependent = _dependent;
@synthesize throwsOrigin = _throwsOrigin;

- (void)dealloc {
    [_dependent release];
    [super dealloc];
}

- (void)setFrameOrigin:(NSPoint)origin {
    [events addObject:@"origin"];
    assert(self.postsFrameChangedNotifications == expectedPosts);
    [super setFrameOrigin:origin];
    if (_throwsOrigin)
        [NSException raise:@"OwnedOriginException" format:@"owned control"];
}

- (void)setFrameSize:(NSSize)size {
    [events addObject:@"size"];
    [super setFrameSize:size];
    if (_dependent != nil)
        [_dependent setFrameSize:size];
}

- (void)resizeSubviewsWithOldSize:(NSSize)size {
    [events addObject:@"children"];
    assert(NSEqualSizes(size, expectedOldSize));
    [super resizeSubviewsWithOldSize:size];
}
@end

@interface FrameObserver : NSObject
- (void)changed:(NSNotification *)notification;
@end

@implementation FrameObserver
- (void)changed:(NSNotification *)notification {
    [events addObject:notification.object == parentView ? @"parent-note" : @"child-note"];
}
@end

static void checkEvents(NSArray *expected) {
    fprintf(stderr, "EVENTS %s\n", [[events description] UTF8String]);
    assert([events isEqualToArray:expected]);
    [events removeAllObjects];
}

static FrameObserver *observe(NSView *parent, NSView *child) {
    parentView = parent;
    childView = child;
    FrameObserver *observer = [[FrameObserver alloc] init];
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:observer selector:@selector(changed:)
                   name:NSViewFrameDidChangeNotification object:parent];
    [center addObserver:observer selector:@selector(changed:)
                   name:NSViewFrameDidChangeNotification object:child];
    return observer;
}

static void finish(TrackingView *parent, NSView *child, FrameObserver *observer) {
    [[NSNotificationCenter defaultCenter] removeObserver:observer];
    [observer release];
    [child removeFromSuperview];
    [child release];
    [parent release];
    parentView = childView = nil;
    [events removeAllObjects];
}

int main(void) {
    @autoreleasepool {
        events = [[NSMutableArray alloc] init];
        for (unsigned autoresize = 0; autoresize < 2; ++autoresize) {
            TrackingView *parent = [[TrackingView alloc] initWithFrame:NSMakeRect(10, 20, 320, 200)];
            assert(events.count == 0);
            assert(NSEqualRects(parent.frame, NSMakeRect(10, 20, 320, 200)));
            NSView *child = [[NSView alloc] initWithFrame:NSMakeRect(3, 4, 30, 40)];
            child.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
            [parent addSubview:child];
            parent.autoresizesSubviews = autoresize;
            parent.postsFrameChangedNotifications = child.postsFrameChangedNotifications = YES;
            FrameObserver *observer = observe(parent, child);
            [events removeAllObjects];

            NSRect frames[] = {NSMakeRect(30, 40, 640, 400), NSMakeRect(30, 40, 800, 450),
                               NSMakeRect(50, 60, 800, 450), NSMakeRect(50, 60, 800, 450),
                               NSMakeRect(50, 60, 900, 420), NSMakeRect(50, 60, 640, 400)};
            for (unsigned i = 0; i < 6; ++i) {
                expectedOldSize = parent.bounds.size;
                [parent setFrame:frames[i]];
                assert(NSEqualRects(parent.frame, frames[i]));
                if (i < 2 || i >= 4)
                    checkEvents(autoresize ? @[@"origin", @"size", @"children", @"child-note", @"parent-note"]
                                           : @[@"origin", @"size", @"parent-note"]);
                else
                    checkEvents(i == 2 ? @[@"origin", @"parent-note", @"size"] : @[@"origin", @"size"]);
            }
            assert(NSEqualSizes(child.frame.size, autoresize ? NSMakeSize(350, 240) : NSMakeSize(30, 40)));
            finish(parent, child, observer);
        }

        TrackingView *parent = [[TrackingView alloc] initWithFrame:NSMakeRect(10, 20, 320, 200)];
        NSView *child = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 320, 200)];
        [parent addSubview:child];
        parent.autoresizesSubviews = NO;
        parent.dependent = child;
        FrameObserver *observer = observe(parent, child);
        [events removeAllObjects];
        [parent setFrame:NSMakeRect(30, 40, 640, 400)];
        assert(NSEqualSizes(child.frame.size, NSMakeSize(640, 400)));
        checkEvents(@[@"origin", @"size", @"parent-note", @"child-note"]);

        NSSize dependentSizes[] = {NSMakeSize(976, 855), NSMakeSize(1511, 751), NSMakeSize(640, 400)};
        for (unsigned i = 0; i < 3; ++i) {
            expectedOldSize = parent.bounds.size;
            [parent setFrame:NSMakeRect(30, 40, dependentSizes[i].width, dependentSizes[i].height)];
            assert(NSEqualSizes(child.frame.size, dependentSizes[i]));
            checkEvents(@[@"origin", @"size", @"parent-note", @"child-note"]);
        }

#ifdef POMLET_TEST_EXCEPTION_RECOVERY
        parent.throwsOrigin = YES;
        BOOL threw = NO;
        @try {
            [parent setFrame:NSMakeRect(50, 60, 800, 450)];
        } @catch (NSException *exception) {
            threw = [exception.name isEqualToString:@"OwnedOriginException"];
        }
        assert(threw);
        checkEvents(@[@"origin"]);
        parent.throwsOrigin = NO;
        [parent setFrameOrigin:NSMakePoint(70, 80)];
        checkEvents(@[@"origin", @"parent-note"]);

#endif

        parent.postsFrameChangedNotifications = NO;
        parent.dependent = nil;
        expectedPosts = NO;
        [parent setFrame:NSMakeRect(90, 100, 900, 500)];
        checkEvents(@[@"origin", @"size"]);
        assert(!parent.postsFrameChangedNotifications);
        finish(parent, child, observer);
        expectedPosts = YES;

        [events release];
        events = nil;
#ifdef POMLET_TEST_EXCEPTION_RECOVERY
        fprintf(stderr, "FRAME SETTER DISPATCH/CHILD/NOTIFICATION/EXCEPTION RECOVERY PASS\n");
#else
        fprintf(stderr, "FRAME SETTER DISPATCH/CHILD/NOTIFICATION PASS\n");
#endif
    }
    return 0;
}
