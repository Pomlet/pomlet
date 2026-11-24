#import <AppKit/AppKit.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

static void check(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "WINDOW CONTENT GUIDE FAIL %s\n", message);
        exit(21);
    }
}

static void equalRect(NSRect actual, NSRect expected, const char *message) {
    BOOL matches = fabs(actual.origin.x - expected.origin.x) < 1e-6 &&
          fabs(actual.origin.y - expected.origin.y) < 1e-6 &&
          fabs(actual.size.width - expected.size.width) < 1e-6 &&
          fabs(actual.size.height - expected.size.height) < 1e-6;
    if (!matches)
        fprintf(stderr, "%s actual=%s expected=%s\n", message,
                NSStringFromRect(actual).UTF8String, NSStringFromRect(expected).UTF8String);
    check(matches, message);
}

static void checkLayout(NSWindow *window, id guide, NSView *child) {
    check(window.contentLayoutGuide == guide, "stable guide identity");
    NSView *owner = [guide isKindOfClass:[NSView class]] ? guide : [guide owningView];
    check(owner == window.contentView.superview, "frame view owns guide");
    [owner layoutSubtreeIfNeeded];
    equalRect([guide frame], window.contentLayoutRect, "guide frame matches content layout rect");
    NSRect expected = [window.contentView convertRect:[guide frame] fromView:owner];
    equalRect(child.frame, expected, "edge constraints follow the content guide");
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        for (NSNumber *style in @[@(NSWindowStyleMaskBorderless),
                @(NSWindowStyleMaskTitled | NSWindowStyleMaskResizable),
                @(NSWindowStyleMaskTitled | NSWindowStyleMaskResizable | NSWindowStyleMaskFullSizeContentView)]) {
            NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 400, 300)
                    styleMask:style.unsignedIntegerValue backing:NSBackingStoreBuffered defer:YES];
            check([window respondsToSelector:@selector(contentLayoutGuide)], "content guide API exists");
            id guide = [window.contentLayoutGuide retain];
            NSLayoutDimension *savedWidth = [[guide widthAnchor] retain];
            NSView *replacement = [[NSView alloc] initWithFrame:NSZeroRect];
            window.contentView = replacement;
            [replacement release];
            check([[savedWidth constraintEqualToConstant:123] firstItem] == guide,
                  "anchors identify the stable guide after content replacement");
            [savedWidth release];

            NSView *child = [[NSView alloc] initWithFrame:NSZeroRect];
            child.translatesAutoresizingMaskIntoConstraints = NO;
            [window.contentView addSubview:child];
            NSArray *constraints = @[
                [child.leftAnchor constraintEqualToAnchor:[guide leftAnchor]],
                [child.rightAnchor constraintEqualToAnchor:[guide rightAnchor]],
                [child.topAnchor constraintEqualToAnchor:[guide topAnchor]],
                [child.bottomAnchor constraintEqualToAnchor:[guide bottomAnchor]]
            ];
            [NSLayoutConstraint activateConstraints:constraints];
            checkLayout(window, guide, child);
            [window setContentSize:NSMakeSize(500, 360)];
            checkLayout(window, guide, child);

            NSRect frame = window.frame;
            NSToolbar *toolbar = [[NSToolbar alloc] initWithIdentifier:@"org.oriel.tests.ContentGuide"];
            window.toolbar = toolbar;
            equalRect(window.frame, frame, "adding a toolbar preserves the window frame");
            checkLayout(window, guide, child);
            toolbar.visible = NO;
            equalRect(window.frame, frame, "hiding a toolbar preserves the window frame");
            checkLayout(window, guide, child);
            toolbar.visible = YES;
            checkLayout(window, guide, child);

            [window setContentSize:NSMakeSize(420, 280)];
            checkLayout(window, guide, child);

            [NSLayoutConstraint deactivateConstraints:constraints];
            [child removeFromSuperview];
            [child release];
            [toolbar release];
            [guide release];
            [window release];
        }

        puts("WINDOW CONTENT GUIDE PASS replacement, anchors, resize, toolbar, full-size content");
    }
    return 0;
}
