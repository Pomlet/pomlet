// A legacy WebView's main frame has a WebFrameView for the view's lifetime,
// which fills the web view, belongs to that frame and contains the document
// view that renders it. It allows scrolling until told otherwise, as the
// WebFrame and WebFrameView references document.
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
#import <AppKit/AppKit.h>
#import <WebKit/WebKit.h>
#include <stdio.h>

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        WebView *view = [[[WebView alloc] initWithFrame:NSMakeRect(0, 0, 200, 100) frameName:nil groupName:nil] autorelease];
        WebFrame *frame = view.mainFrame;
        WebFrameView *frameView = frame.frameView;

        BOOL owned = frameView != nil && frame.frameView == frameView && frameView.webFrame == frame &&
            [frameView isDescendantOf:view];

        [view setFrameSize:NSMakeSize(320, 240)];
        BOOL fills = NSEqualRects([frameView convertRect:frameView.bounds toView:view], view.bounds);

        NSView *document = frameView.documentView;
        BOOL documentView = document != nil && frameView.documentView == document &&
            [document isDescendantOf:frameView] && document != frameView;

        BOOL scrolling = frameView.allowsScrolling;
        frameView.allowsScrolling = NO;
        scrolling = scrolling && !frameView.allowsScrolling;
        frameView.allowsScrolling = YES;
        scrolling = scrolling && frameView.allowsScrolling;

        printf("Legacy WebFrameView: owned=%d fills=%d documentView=%d scrolling=%d\n", owned, fills, documentView, scrolling);
        return owned && fills && documentView && scrolling ? 0 : 2;
    }
}
