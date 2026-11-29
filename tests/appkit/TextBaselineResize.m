#import <AppKit/AppKit.h>
#include <assert.h>
#include <math.h>
#include <stdio.h>

static void check(BOOL first) {
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 300, 200)
        styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:YES];
    window.releasedWhenClosed = NO;
    NSView *root = window.contentView;
    NSTextField *label = [[NSTextField alloc] initWithFrame:NSZeroRect];
    label.translatesAutoresizingMaskIntoConstraints = NO;
    label.bezeled = NO;
    label.bordered = NO;
    label.drawsBackground = NO;
    label.editable = NO;
    label.stringValue = @"one two three four five six seven eight";
    label.font = [NSFont systemFontOfSize:14];
    [label.cell setWraps:YES];
    [label.cell setScrollable:NO];
    [root addSubview:label];
    NSLayoutConstraint *width = [label.widthAnchor constraintEqualToConstant:80];
    NSLayoutConstraint *baseline = first ?
        [label.firstBaselineAnchor constraintEqualToAnchor:root.topAnchor constant:30] :
        [label.lastBaselineAnchor constraintEqualToAnchor:root.bottomAnchor constant:-30];
    [NSLayoutConstraint activateConstraints:@[
        width, [label.heightAnchor constraintEqualToConstant:70],
        [label.leadingAnchor constraintEqualToAnchor:root.leadingAnchor], baseline
    ]];
    for (unsigned pass = 0; pass < 2; ++pass) {
        width.constant = pass ? 150 : 80;
        NSRect oldRoot = root.frame;
        NSRect oldLabel = label.frame;
        NSSize fitting = root.fittingSize;
        assert(isfinite(fitting.width) && isfinite(fitting.height));
        assert(NSEqualRects(root.frame, oldRoot) && NSEqualRects(label.frame, oldLabel));

        [window layoutIfNeeded];
        assert(label.frame.size.width == width.constant + label.alignmentRectInsets.left + label.alignmentRectInsets.right);
        assert(label.frame.size.height == 70);
        CGFloat local = first ? label.firstBaselineOffsetFromTop :
            label.bounds.size.height - label.lastBaselineOffsetFromBottom;
        NSPoint position = [label convertPoint:NSMakePoint(0, local) toView:root];
        assert(fabs(position.y - (first ? 170 : 30)) < 0.01);
        assert(baseline.active && baseline.priority == 1000);
    }
    [window close];
    [window release];
    [label release];
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        check(YES);
        check(NO);
        puts("TEXT BASELINE RESIZE PASS first and last baselines use proposed wrapping widths");
    }
}
