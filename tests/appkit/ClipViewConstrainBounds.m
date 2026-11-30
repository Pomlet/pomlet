// NSClipView constrains its bounds through -constrainBoundsRect: (macOS 10.9 and later), both
// when scrolling and when it is resized, so a subclass can centre a document smaller than the clip view. An override
// of the deprecated -constrainScrollPoint: still decides too.
#import <AppKit/AppKit.h>
#include <stdio.h>

static unsigned checks;
static void check(BOOL value, const char *name) {
    if (!value) {
        fprintf(stderr, "FAIL %s\n", name);
        exit(1);
    }
    ++checks;
}

@interface CentringClipView : NSClipView
@end
@implementation CentringClipView
- (NSRect)constrainBoundsRect:(NSRect)proposed {
    NSRect bounds = [super constrainBoundsRect:proposed];
    NSRect document = [[self documentView] frame];
    if (document.size.width < bounds.size.width)
        bounds.origin.x = NSMinX(document) - (bounds.size.width - document.size.width) / 2;
    if (document.size.height < bounds.size.height)
        bounds.origin.y = NSMinY(document) - (bounds.size.height - document.size.height) / 2;
    return bounds;
}
@end

@interface ScrollPointClipView : NSClipView
@end
@implementation ScrollPointClipView
- (NSPoint)constrainScrollPoint:(NSPoint)point {
    return NSMakePoint(-7, -9);
}
@end

static NSClipView *clipView(Class class, NSSize clipSize, NSSize documentSize) {
    NSClipView *clip = [[[class alloc] initWithFrame:NSMakeRect(0, 0, clipSize.width, clipSize.height)] autorelease];
    [clip setDocumentView:[[[NSView alloc] initWithFrame:NSMakeRect(0, 0, documentSize.width, documentSize.height)]
                              autorelease]];
    return clip;
}

static void centringOverride(void) {
    NSClipView *clip = clipView([CentringClipView class], NSMakeSize(300, 300), NSMakeSize(100, 100));
    [clip scrollToPoint:NSZeroPoint];
    check(NSEqualPoints([clip bounds].origin, NSMakePoint(-100, -100)), "scrolling centres the document");

    [clip setFrameSize:NSMakeSize(500, 300)];
    check(NSEqualPoints([clip bounds].origin, NSMakePoint(-200, -100)), "resizing centres the document again");
}

static void defaultClamps(void) {
    NSClipView *clip = clipView([NSClipView class], NSMakeSize(100, 100), NSMakeSize(400, 300));
    [clip scrollToPoint:NSMakePoint(1000, -50)];
    check(NSEqualPoints([clip bounds].origin, NSMakePoint(300, 0)), "bounds stay inside a larger document");

    NSRect constrained = [clip constrainBoundsRect:NSMakeRect(30, 40, 500, 500)];
    check(NSEqualRects(constrained, NSMakeRect(0, 0, 500, 500)), "a smaller document pins the origin");
}

static void scrollPointOverride(void) {
    NSClipView *clip = clipView([ScrollPointClipView class], NSMakeSize(100, 100), NSMakeSize(400, 300));
    [clip scrollToPoint:NSMakePoint(50, 50)];
    check(NSEqualPoints([clip bounds].origin, NSMakePoint(-7, -9)), "a -constrainScrollPoint: override decides");
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        centringOverride(); defaultClamps(); scrollPointOverride();
        printf("PASS clip view constrain bounds %u checks\n", checks);
    }
    return 0;
}
