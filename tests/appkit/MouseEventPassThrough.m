// A mouse event that reaches NSView's own handler (the hit view does not override it, or
// calls super) goes to the frontmost sibling behind the view that is hit at the event's
// location; without one, to the next responder. Apple TN3212 describes this for the
// responder-based model. The expected results are black-box observations on macOS 27.2.1
// (events through -[NSWindow sendEvent:]).
#import <AppKit/AppKit.h>
#include <stdio.h>

static NSMutableString *trace;
static NSWindow *window;
static int checks, failures;

@interface Plain : NSView
@end

@implementation Plain
- (BOOL) acceptsFirstMouse: (NSEvent *) event { return YES; }
@end

@interface Logging : NSView
@property (copy) NSString *name;
@end

@implementation Logging
- (BOOL) acceptsFirstMouse: (NSEvent *) event { return YES; }
- (void) log: (const char *) what { [trace appendFormat: @"%s:%@ ", what, self.name]; }
- (void) mouseDown: (NSEvent *) event { [self log: "down"]; }
- (void) mouseUp: (NSEvent *) event { [self log: "up"]; }
- (void) mouseDragged: (NSEvent *) event { [self log: "drag"]; }
- (void) rightMouseDown: (NSEvent *) event { [self log: "rdown"]; }
- (void) rightMouseUp: (NSEvent *) event { [self log: "rup"]; }
- (void) otherMouseDown: (NSEvent *) event { [self log: "odown"]; }
@end

@interface SuperCaller : NSView
@end

@implementation SuperCaller
- (BOOL) acceptsFirstMouse: (NSEvent *) event { return YES; }

- (void) mouseDown: (NSEvent *) event {
    [trace appendString: @"down:supercaller "];
    [super mouseDown: event];
}
@end

@interface Responder : NSResponder
@end

@implementation Responder
- (void) mouseDown: (NSEvent *) event { [trace appendString: @"down:responder "]; }
@end

static Logging *logging(NSString *name, NSRect frame) {
    Logging *view = [[[Logging alloc] initWithFrame: frame] autorelease];
    view.name = name;
    return view;
}

static NSEvent *mouseEvent(NSEventType type, NSPoint point) {
    return [NSEvent mouseEventWithType: type location: point modifierFlags: 0 timestamp: 0
                          windowNumber: window.windowNumber context: nil eventNumber: 0
                            clickCount: 1 pressure: 1];
}

static void post(NSEventType type, NSPoint point) {
    [window sendEvent: mouseEvent(type, point)];
}

static void expect(const char *name, NSString *expected) {
    BOOL passed = [trace isEqualToString: expected];
    checks++;
    if (!passed)
        failures++;
    printf("CHECK %s %s: got \"%s\"\n", passed ? "PASS" : "FAIL", name, trace.UTF8String);
    [trace setString: @""];
}

// container (logs) > [below (logs) 0..50, overlay 0..100 added last]
static NSView *overlaid(Class overlayClass) {
    Logging *container = logging(@"container", NSMakeRect(0, 0, 100, 100));
    NSView *overlay = [[[overlayClass alloc] initWithFrame: NSMakeRect(0, 0, 100, 100)] autorelease];
    [container addSubview: logging(@"below", NSMakeRect(0, 0, 50, 100))];
    [container addSubview: overlay];
    window.contentView = container;
    return overlay;
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        trace = [NSMutableString string];
        window = [[NSWindow alloc] initWithContentRect: NSMakeRect(200, 200, 100, 100)
                                             styleMask: NSWindowStyleMaskTitled
                                               backing: NSBackingStoreBuffered
                                                 defer: NO];
        [window makeKeyAndOrderFront: nil];
        [[NSRunLoop currentRunLoop] runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.2]];

        NSView *overlay = overlaid([Plain class]);
        post(NSEventTypeLeftMouseDown, NSMakePoint(20, 50));
        expect("down on an overlay goes to the covered sibling", @"down:below ");
        post(NSEventTypeLeftMouseUp, NSMakePoint(20, 50));
        expect("up goes to the covered sibling", @"up:below ");
        post(NSEventTypeLeftMouseDown, NSMakePoint(80, 50));
        expect("down where no sibling is covered goes to the superview", @"down:container ");
        post(NSEventTypeRightMouseDown, NSMakePoint(20, 50));
        expect("right down goes to the covered sibling", @"rdown:below ");
        post(NSEventTypeRightMouseUp, NSMakePoint(20, 50));
        expect("right up goes to the covered sibling", @"rup:below ");
        post(NSEventTypeOtherMouseDown, NSMakePoint(20, 50));
        expect("other down goes to the covered sibling", @"odown:below ");
        post(NSEventTypeLeftMouseDown, NSMakePoint(20, 50));
        post(NSEventTypeLeftMouseDragged, NSMakePoint(25, 50));
        post(NSEventTypeLeftMouseUp, NSMakePoint(25, 50));
        expect("down, drag and up go to the covered sibling", @"down:below drag:below up:below ");

        [overlay mouseDown: mouseEvent(NSEventTypeLeftMouseDown, NSMakePoint(20, 50))];
        expect("a direct mouseDown: goes to the covered sibling", @"down:below ");

        overlaid([SuperCaller class]);
        post(NSEventTypeLeftMouseDown, NSMakePoint(20, 50));
        expect("an override calling super passes on", @"down:supercaller down:below ");

        overlay = overlaid([Plain class]);
        Responder *responder = [[Responder new] autorelease];
        overlay.nextResponder = responder;
        post(NSEventTypeLeftMouseDown, NSMakePoint(20, 50));
        expect("a covered sibling comes before the next responder", @"down:below ");
        post(NSEventTypeLeftMouseDown, NSMakePoint(80, 50));
        expect("without a covered sibling the next responder gets it", @"down:responder ");

        Logging *container = logging(@"container", NSMakeRect(0, 0, 100, 100));
        [container addSubview: logging(@"bottom", NSMakeRect(0, 0, 100, 100))];
        [container addSubview: [[[Plain alloc] initWithFrame: NSMakeRect(0, 0, 50, 100)] autorelease]];
        [container addSubview: [[[Plain alloc] initWithFrame: NSMakeRect(0, 0, 100, 100)] autorelease]];
        window.contentView = container;
        post(NSEventTypeLeftMouseDown, NSMakePoint(20, 50));
        expect("passing on continues through plain views", @"down:bottom ");

        container = logging(@"container", NSMakeRect(0, 0, 100, 100));
        Logging *wrapper = logging(@"wrapper", NSMakeRect(0, 0, 100, 100));
        [wrapper addSubview: [[[Plain alloc] initWithFrame: NSMakeRect(0, 0, 100, 100)] autorelease]];
        [container addSubview: logging(@"sibling", NSMakeRect(0, 0, 50, 100))];
        [container addSubview: wrapper];
        window.contentView = container;
        post(NSEventTypeLeftMouseDown, NSMakePoint(20, 50));
        expect("a superview in front comes before its covered sibling", @"down:wrapper ");

        container = logging(@"container", NSMakeRect(0, 0, 100, 100));
        Plain *plainWrapper = [[[Plain alloc] initWithFrame: NSMakeRect(0, 0, 100, 100)] autorelease];
        [plainWrapper addSubview: [[[Plain alloc] initWithFrame: NSMakeRect(0, 0, 100, 100)] autorelease]];
        [container addSubview: logging(@"sibling", NSMakeRect(0, 0, 50, 100))];
        [container addSubview: plainWrapper];
        window.contentView = container;
        post(NSEventTypeLeftMouseDown, NSMakePoint(20, 50));
        expect("a plain superview passes on to what it covers", @"down:sibling ");

        overlay = overlaid([Plain class]);
        [overlay addSubview: logging(@"overlaychild", NSMakeRect(60, 0, 40, 100))];
        post(NSEventTypeLeftMouseDown, NSMakePoint(20, 50));
        expect("subviews elsewhere do not matter", @"down:below ");

        printf("RESULT checks=%d failures=%d\n", checks, failures);
    }
    return failures == 0 ? 0 : 1;
}
