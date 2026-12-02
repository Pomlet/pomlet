#import <AppKit/AppKit.h>
#import <objc/runtime.h>

static NSUInteger checks;
static BOOL armed;
static BOOL nestedResize;
static BOOL nestedCompleted;

static void Require(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "RESIZE CACHE FAIL %s\n", message);
        exit(21);
    }
}

static void CheckParent(NSView *parent, const char *stage) {
    if (!armed)
        return;

    NSRect expected = parent.frame;
    NSRect actual = [parent convertRect:parent.bounds toView:nil];
    fprintf(stderr, "RESIZE CACHE stage=%s expected=%g,%g,%g,%g actual=%g,%g,%g,%g\n",
            stage, expected.origin.x, expected.origin.y, expected.size.width, expected.size.height,
            actual.origin.x, actual.origin.y, actual.size.width, actual.size.height);
    Require(NSEqualRects(expected, actual), "callback observes current parent coordinates");
    checks++;
}

#ifdef POMLET_OWNED
static void CheckContext(NSView *child) {
    id context = object_getIvar(child, class_getInstanceVariable([NSView class], "_layerContext"));
    Require(context != nil, "unlayered parent leaves child as a context root");
    Ivar frameIvar = class_getInstanceVariable([context class], "_frame");
    Require(frameIvar != NULL, "owned context exposes its actual stored frame");
    NSRect actual;
    memcpy(&actual, (char *)context + ivar_getOffset(frameIvar), sizeof(actual));
    NSRect expected = [child.superview convertRect:child.frame toView:nil];
    fprintf(stderr, "RESIZE CONTEXT expected=%g,%g,%g,%g actual=%g,%g,%g,%g\n",
            expected.origin.x, expected.origin.y, expected.size.width, expected.size.height,
            actual.origin.x, actual.origin.y, actual.size.width, actual.size.height);
    Require(NSEqualRects(expected, actual), "context stores current child window coordinates");
}
#endif

@interface Parent : NSView
@end
@implementation Parent
- (BOOL)isFlipped { return YES; }
- (void)resizeSubviewsWithOldSize:(NSSize)oldSize {
    CheckParent(self, "parent-resize-entry");
    [super resizeSubviewsWithOldSize:oldSize];
    CheckParent(self, "parent-resize-exit");
}
@end

@interface Child : NSView
@end
@implementation Child
- (void)setFrame:(NSRect)frame {
    [super setFrame:frame];
    CheckParent(self.superview, "child-set-frame");
}
- (void)resizeWithOldSuperviewSize:(NSSize)oldSize {
    [super resizeWithOldSuperviewSize:oldSize];
    CheckParent(self.superview, "child-autoresize");
    if (armed && nestedResize && !nestedCompleted) {
        nestedCompleted = YES;
        NSRect frame = self.superview.frame;
        frame.size.height = 900;
        [self.superview setFrame:frame];
        CheckParent(self.superview, "child-after-nested-resize");
    }
}
@end

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    [NSApplication sharedApplication];
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 400, 1000)
            styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed = NO;
    NSView *content = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 400, 1000)];
    window.contentView = content;
    Parent *parent = [[Parent alloc] initWithFrame:NSMakeRect(0, 55, 400, 480)];
    Child *child = [[Child alloc] initWithFrame:NSMakeRect(0, 0, 400, 480)];
    child.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [content addSubview:parent];
    [parent addSubview:child];
    child.wantsLayer = YES;

    // Warm both parent and child caches before the resize callback can use them.
    [parent convertRect:parent.bounds toView:nil];
    [child convertRect:child.bounds toView:nil];
    armed = YES;
    parent.frame = NSMakeRect(0, 55, 400, 855);
    Require(checks >= 3, "parent and child resize callbacks were exercised");
    Require(parent.frame.size.height == 855 && child.frame.size.height == 855,
            "first resize preserves normal autoresizing");

#ifdef POMLET_OWNED
    CheckContext(child);
#endif
    nestedResize = YES;
    parent.frame = NSMakeRect(0, 55, 400, 800);
    Require(nestedCompleted, "nested resize callback was exercised once");
    Require(parent.frame.size.height == 900 && child.frame.size.height == 900,
            "nested resize preserves latest frames");
    CheckParent(parent, "final");
#ifdef POMLET_OWNED
    CheckContext(child);
#endif
    armed = NO;
    [window close];
    [child release];
    [parent release];
    [content release];
    [window release];
    [pool drain];
    fprintf(stderr, "RESIZE CURRENT TRANSFORMS AND BOUNDED REENTRANCY PASS checks=%lu\n",
            (unsigned long)checks);
    return 0;
}
