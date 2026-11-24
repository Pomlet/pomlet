#import <AppKit/AppKit.h>
#include <assert.h>

static NSMutableArray *events;
static NSWindow *owner;
static unsigned destroyedControllers;
static unsigned destroyedPanels;

@interface OwnedController : NSViewController
@end

@implementation OwnedController
- (void)loadView {
    assert(owner.contentViewController == self);
    [events addObject:@"load"];
    self.view = [[[NSView alloc] initWithFrame:NSMakeRect(7, 9, 111, 83)] autorelease];
}

- (void)viewDidLoad {
    [events addObject:@"loaded"];
}

- (void)viewWillAppear { [events addObject:@"willAppear"]; }
- (void)viewDidAppear { [events addObject:@"didAppear"]; }
- (void)viewWillDisappear { [events addObject:@"willDisappear"]; }
- (void)viewDidDisappear { [events addObject:@"didDisappear"]; }

- (void)dealloc {
    ++destroyedControllers;
    [super dealloc];
}
@end

@interface OwnedWindow : NSWindow
@end

@implementation OwnedWindow
- (void)setContentView:(NSView *)view {
    [events addObject:@"install"];
    [super setContentView:view];
}
@end

@interface OwnedPanel : NSPanel
@end

@implementation OwnedPanel
- (void)dealloc {
    ++destroyedPanels;
    [super dealloc];
}
@end

static void checkEvents(NSArray *expected) {
    fprintf(stderr, "EVENTS %s\n", events.description.UTF8String);
    assert([events isEqualToArray:expected]);
    [events removeAllObjects];
}

static NSWindow *makeWindow(Class type, NSWindowStyleMask style) {
    NSWindow *window = [[type alloc] initWithContentRect:NSMakeRect(20, 30, 320, 200)
                                             styleMask:style backing:NSBackingStoreBuffered defer:YES];
    window.releasedWhenClosed = NO;
    return window;
}

int main(void) {
    @autoreleasepool {
        events = [[NSMutableArray alloc] init];
        owner = makeWindow([OwnedWindow class], NSWindowStyleMaskBorderless);
        assert(owner.contentViewController == nil && owner.contentView != nil);
        [events removeAllObjects];

        @autoreleasepool {
            OwnedController *controller = [[OwnedController alloc] init];
            owner.contentViewController = controller;
            assert(owner.contentViewController == controller);
            assert(owner.contentView == controller.view);
            assert(NSEqualRects(owner.contentView.frame, NSMakeRect(0, 0, 111, 83)));
            assert(NSEqualSizes(owner.frame.size, NSMakeSize(111, 83)));
            checkEvents(@[@"load", @"loaded", @"install"]);
            [controller release];
        }
        assert(destroyedControllers == 0);
        @autoreleasepool {
            owner.contentViewController = owner.contentViewController;
            checkEvents(@[]);
            owner.contentView = owner.contentView;
            assert(owner.contentViewController != nil);
            checkEvents(@[@"install"]);
        }

        @autoreleasepool {
            NSView *view = [[NSView alloc] initWithFrame:NSMakeRect(3, 4, 55, 66)];
            owner.contentView = view;
            assert(owner.contentViewController == nil && owner.contentView == view);
            assert(NSEqualSizes(view.frame.size, NSMakeSize(111, 83)));
            [view release];
            checkEvents(@[@"install"]);
        }
        assert(destroyedControllers == 1);

        @autoreleasepool {
            OwnedController *controller = [[OwnedController alloc] init];
            controller.view = [[[NSView alloc] initWithFrame:NSMakeRect(4, 5, 222, 144)] autorelease];
            owner.contentViewController = controller;
            assert(NSEqualSizes(owner.frame.size, NSMakeSize(222, 144)));
            checkEvents(@[@"install"]);
            NSView *oldView = [owner.contentView retain];
            owner.contentViewController = nil;
            assert(owner.contentViewController == nil);
            assert(owner.contentView != nil && owner.contentView != oldView);
            assert(NSEqualRects(owner.contentView.frame, NSMakeRect(0, 0, 222, 144)));
            checkEvents(@[@"install"]);
            [oldView release];
            [controller release];
        }
        assert(destroyedControllers == 2);

        @autoreleasepool {
            OwnedController *controller = [[OwnedController alloc] init];
            owner.contentViewController = controller;
            checkEvents(@[@"load", @"loaded", @"install"]);
            owner.contentView = nil;
            assert(owner.contentViewController == nil && owner.contentView == nil);
            checkEvents(@[@"install"]);
            [controller release];
        }
        assert(destroyedControllers == 3);
        [owner close];
        [owner release];
        owner = nil;

        @autoreleasepool {
            owner = makeWindow([OwnedPanel class], NSWindowStyleMaskTitled);
            OwnedController *controller = [[OwnedController alloc] init];
            controller.view = [[[NSView alloc] initWithFrame:NSMakeRect(1, 2, 180, 100)] autorelease];
            owner.contentViewController = controller;
            assert(owner.contentViewController == controller && owner.contentView == controller.view);
            assert(NSEqualSizes(owner.contentView.frame.size, NSMakeSize(180, 100)));
            [controller release];
            [owner close];
            [owner release];
            owner = nil;
        }
        for (unsigned attempt = 0; attempt < 3 && destroyedPanels == 0; ++attempt) {
            @autoreleasepool {
                [NSApp nextEventMatchingMask:0 untilDate:[NSDate distantPast]
                                      inMode:NSDefaultRunLoopMode dequeue:YES];
            }
        }
        fprintf(stderr, "TEARDOWN panels=%u controllers=%u\n", destroyedPanels, destroyedControllers);
        assert(destroyedPanels == 1);
        assert(destroyedControllers == 4);
        [events release];
        events = nil;
        fprintf(stderr, "WINDOW CONTENT CONTROLLER/OWNERSHIP/REPLACEMENT/PANEL PASS\n");
    }
    return 0;
}
