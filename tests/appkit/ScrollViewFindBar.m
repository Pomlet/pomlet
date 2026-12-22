#import <AppKit/AppKit.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

static void check(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "FINDBAR FAIL %s\n", message);
        exit(1);
    }
}

int main(void) {
    @autoreleasepool {
        alarm(30);
        [NSApplication sharedApplication];

        NSScrollView *scrollView = [[NSScrollView alloc] initWithFrame:NSMakeRect(0, 0, 200, 300)];
        [scrollView setDocumentView:[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 200, 1000)]];
        check([scrollView conformsToProtocol:@protocol(NSTextFinderBarContainer)], "scroll view is a find bar container");
        check([scrollView findBarView] == nil, "no find bar by default");
        check(![scrollView isFindBarVisible], "find bar hidden by default");
        check([scrollView findBarPosition] == NSScrollViewFindBarPositionAboveHorizontalRuler, "default position");

        NSView *bar = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 50, 30)];
        [scrollView setFindBarView:bar];
        check([scrollView findBarView] == bar, "find bar view is kept");
        check([bar superview] == nil, "a hidden find bar is not shown");
        check(NSHeight([[scrollView contentView] frame]) == 300, "a hidden find bar takes no room");

        [scrollView setFindBarVisible:YES];
        NSRect barFrame = [bar frame];
        NSRect content = [[scrollView contentView] frame];
        printf("FINDBAR top bar=%s content=%s\n", NSStringFromRect(barFrame).UTF8String,
                NSStringFromRect(content).UTF8String);
        check([bar superview] == scrollView, "a visible find bar is a subview");
        check(NSHeight(barFrame) == 30 && NSWidth(barFrame) == 200, "the find bar keeps its height and spans the width");
        check(NSHeight(content) == 270, "the content gives the find bar room");
        check(NSMinY(barFrame) == 0 && NSMinY(content) == 30, "the find bar is above the content");

        [scrollView setFindBarPosition:NSScrollViewFindBarPositionBelowContent];
        barFrame = [bar frame];
        content = [[scrollView contentView] frame];
        check(NSMinY(content) == 0 && NSMinY(barFrame) == 270, "the find bar is below the content");

        [bar setFrameSize:NSMakeSize(200, 50)];
        [scrollView findBarViewDidChangeHeight];
        check(NSHeight([[scrollView contentView] frame]) == 250, "the content follows the find bar's height");

        [scrollView setFindBarVisible:NO];
        check([bar superview] == nil, "hiding removes the find bar");
        check(NSHeight([[scrollView contentView] frame]) == 300, "hiding gives the room back");
        check([scrollView findBarView] == bar, "hiding keeps the find bar view");

        puts("FINDBAR PASS");
    }
    return 0;
}
