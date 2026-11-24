#import <AppKit/AppKit.h>
#include <stdio.h>
#include <stdlib.h>

static void check(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "SPLIT ARRANGED FAIL %s\n", message);
        exit(23);
    }
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSSplitView *split = [[NSSplitView alloc] initWithFrame:NSMakeRect(0, 0, 500, 300)];
        NSView *a = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)];
        NSView *b = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)];
        NSView *overlay = [[NSView alloc] initWithFrame:NSMakeRect(11, 13, 7, 9)];
        check([split respondsToSelector:@selector(addArrangedSubview:)], "arranged pane API exists");
        check(split.arrangesAllSubviews, "arrange all by default");
        [split addArrangedSubview:a];
        [split addSubview:b];
        check([split.arrangedSubviews isEqual:split.subviews], "default arranges ordinary subviews");
        split.arrangesAllSubviews = NO;
        check([split.arrangedSubviews isEqual:@[a, b]], "disabling all preserves current panes");
        [split addSubview:overlay];
        NSArray *snapshot = [split.arrangedSubviews retain];
        [split insertArrangedSubview:b atIndex:0];
        check([split.arrangedSubviews isEqual:@[b, a]], "existing pane moves in arranged order");
        check([snapshot isEqual:@[a, b]], "arranged getter returns a snapshot");
        [snapshot release];
        check([split.subviews isEqual:@[a, b, overlay]], "arranged order is independent of subview order");
        NSRect untouched = overlay.frame;
        [split adjustSubviews];
        check(NSEqualRects(overlay.frame, untouched), "pane layout leaves overlay geometry intact");
        [split removeArrangedSubview:a];
        check(a.superview == split && [split.arrangedSubviews isEqual:@[b]], "explicit removal preserves subview");
        [split addArrangedSubview:a];
        [b removeFromSuperview];
        check([split.arrangedSubviews isEqual:@[a]], "hierarchy removal drops arranged pane");
        [overlay removeFromSuperview];
        split.arrangesAllSubviews = YES;
        check([split.arrangedSubviews isEqual:split.subviews], "enabling all follows physical subviews");
        [split addArrangedSubview:overlay];
        [split removeArrangedSubview:overlay];
        check(overlay.superview == nil, "default removal detaches subview");
        [split insertArrangedSubview:b atIndex:0];
        check([split.arrangedSubviews isEqual:@[b, a]], "default insert orders physical subviews");
        [split release];
        [a release];
        [b release];
        [overlay release];
        puts("SPLIT ARRANGED PASS membership, ordering, removal, overlay layout, both modes");
    }
    return 0;
}
