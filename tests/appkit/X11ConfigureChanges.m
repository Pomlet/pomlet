#import <AppKit/AppKit.h>
#include <X11/Xlib.h>
#include <assert.h>
#include <stdio.h>

// Owned event-dispatch regression: substitute only the X server geometry query.
@interface NSObject (OwnedConfigureDispatch)
+ (id)currentDisplay;
- (void)setWindow:(id)window forID:(XID)identifier;
- (void)postXEvent:(XEvent *)event;
@end

@interface ConfigureDelegate : NSObject {
@public
    unsigned moves, resizes;
    NSRect lastFrame;
}
@end
@implementation ConfigureDelegate
- (void)platformWindow:(id)window frameChanged:(NSRect)frame didSize:(BOOL)didSize {
    if (didSize) resizes++; else moves++;
    lastFrame = frame;
}
@end

@interface GeometryWindow : NSObject {
@public
    NSRect currentFrame, serverFrame;
    ConfigureDelegate *receiver;
}
@end
@implementation GeometryWindow
- (NSRect)frame { return currentFrame; }
- (void)frameChanged { currentFrame = serverFrame; }
- (BOOL)noteConfigureGeometryChanged:(XConfigureEvent *)event { return YES; }
- (id)delegate { return receiver; }
@end

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        id display = [NSClassFromString(@"X11Display") currentDisplay];
        assert(display != nil);
        ConfigureDelegate *receiver = [ConfigureDelegate new];
        GeometryWindow *window = [GeometryWindow new];
        window->receiver = receiver;
        window->currentFrame = window->serverFrame = NSMakeRect(10, 20, 300, 200);
        const XID identifier = 0x7ffef123;
        [display setWindow:window forID:identifier];
        XEvent event = {0};
        event.xconfigure.type = ConfigureNotify;
        event.xconfigure.window = identifier;
        event.xconfigure.event = identifier;

        [display postXEvent:&event];
        assert(receiver->moves == 0 && receiver->resizes == 0);
        window->serverFrame.origin.x += 20;
        [display postXEvent:&event];
        assert(receiver->moves == 1 && receiver->resizes == 0);
        assert(NSEqualRects(receiver->lastFrame, window->serverFrame));
        [display postXEvent:&event];
        assert(receiver->moves == 1 && receiver->resizes == 0);
        window->serverFrame.size.width += 50;
        [display postXEvent:&event];
        assert(receiver->moves == 1 && receiver->resizes == 1);
        window->serverFrame.origin.y -= 10;
        [display postXEvent:&event];
        assert(receiver->moves == 2 && receiver->resizes == 1);
        [display postXEvent:&event];
        assert(receiver->moves == 2 && receiver->resizes == 1);

        [display setWindow:nil forID:identifier];
        [window release];
        [receiver release];
        puts("PASS X11 configure moves, resizes and duplicate suppression");
    }
    return 0;
}
