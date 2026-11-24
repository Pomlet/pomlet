#import <AppKit/AppKit.h>
#include <stdio.h>
#include <assert.h>

// The positional row enrolls the manual branch in the outer solver without
// propagating its width minimum through the fixed-size host.
static NSView *host, *leaf;

@interface ManualParent : NSView
@end

@implementation ManualParent
- (void)resizeSubviewsWithOldSize:(NSSize)oldSize {
    [super resizeSubviewsWithOldSize:oldSize];
    host.frame = self.bounds;
}
@end

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 60, 40)
            styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:YES];
        NSView *root = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 60, 40)];
        window.contentView = root;
        root.translatesAutoresizingMaskIntoConstraints = NO;
        ManualParent *parent = [[ManualParent alloc] initWithFrame:NSZeroRect];
        parent.translatesAutoresizingMaskIntoConstraints = NO;
        host = [[NSView alloc] initWithFrame:NSZeroRect];
        host.autoresizingMask = 0;
        leaf = [[NSView alloc] initWithFrame:NSZeroRect];
        leaf.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        [root addSubview:parent];
        [parent addSubview:host];
        [host addSubview:leaf];
        [NSLayoutConstraint activateConstraints:@[
            [parent.leadingAnchor constraintEqualToAnchor:root.leadingAnchor],
            [parent.bottomAnchor constraintEqualToAnchor:root.bottomAnchor],
            [parent.widthAnchor constraintEqualToConstant:100],
            [parent.heightAnchor constraintEqualToConstant:40],
            [leaf.leadingAnchor constraintEqualToAnchor:host.leadingAnchor],
            [leaf.widthAnchor constraintGreaterThanOrEqualToConstant:20]]];
        [root setNeedsLayout:YES];
        [parent setNeedsLayout:YES];
        @try {
            [root layoutSubtreeIfNeeded];
            for (NSView *v in @[root, parent, host, leaf]) {
                NSRect f = v.frame;
                printf("VIEW %s %.17g,%.17g,%.17g,%.17g layout=%d update=%d\n",
                    object_getClassName(v), f.origin.x, f.origin.y, f.size.width, f.size.height,
                    v.needsLayout, v.needsUpdateConstraints);
                assert(!v.needsLayout && !v.needsUpdateConstraints);
                assert(v.frame.size.width == (v == root ? 60 : 100));
                assert(v.frame.size.height == 40);
            }
            assert(!window.visible);
            puts("PASS manual resize during constraint layout, window unshown");
        } @catch (NSException *e) {
            printf("FAIL %s\n", e.name.UTF8String);
            return 1;
        }

        [window release];
        [leaf release];
        [host release];
        [parent release];
        [root release];
        host = leaf = nil;
    }
}
