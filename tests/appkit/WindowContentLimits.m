#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

int main(void) {
    @autoreleasepool {
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 800, 600)
            styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskResizable
            backing:NSBackingStoreBuffered defer:YES];
        window.releasedWhenClosed = NO;
        window.contentMinSize = NSMakeSize(692, 546);
        NSSize frameMinimum = [window frameRectForContentRect:NSMakeRect(0, 0, 692, 546)].size;
        assert(NSEqualSizes(window.minSize, frameMinimum));
        window.minSize = NSMakeSize(500, 400);
        NSSize contentMinimum = [window contentRectForFrameRect:NSMakeRect(0, 0, 500, 400)].size;
        assert(NSEqualSizes(window.contentMinSize, contentMinimum));
        [window close];
        [window release];
    }
    puts("WINDOW CONTENT LIMITS PASS content and frame minima remain consistent");
}
