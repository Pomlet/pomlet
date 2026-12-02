#import <AppKit/AppKit.h>
#import <WebKit/WKWebView.h>
#include <stdio.h>
#include <stdint.h>

// Driven by the Linux browser probe on a private display. The companion receives
// only the native child-window identifier and signals completion with a file.
@interface NSWindow (PomletNativeBrowserFixture)
- (id)platformWindow;
@end

@protocol NativeBrowserParent <NSObject>
- (id)createSubWindowWithFrame:(CGRect)frame;
@end

@protocol NativeBrowserChild <NSObject>
- (void *)nativeWindow;
@end

int main(int argc, char **argv)
{
    if (argc != 2)
        return 2;

    @autoreleasepool {
        NSString *donePath = [NSString stringWithUTF8String:argv[1]];
        [NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 640, 480)
            styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
        [window setReleasedWhenClosed:NO];
        WKWebView *view = [[WKWebView alloc] initWithFrame:NSMakeRect(20, 20, 600, 400)];
        [window.contentView addSubview:view];
        [window orderFront:nil];
        [window displayIfNeeded];
        id<NativeBrowserParent> platform = [window platformWindow];
        id<NativeBrowserChild> child = [[platform createSubWindowWithFrame:
            [view convertRect:view.bounds toView:nil]] retain];
        printf("NATIVE_BROWSER_PARENT %llu\n", (unsigned long long)(uintptr_t)[child nativeWindow]);
        fflush(stdout);

        NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:20];
        BOOL done = NO;
        while (!(done = [[NSFileManager defaultManager] fileExistsAtPath:donePath]) &&
            [deadline timeIntervalSinceNow] > 0) {
            NSEvent *event = [NSApp nextEventMatchingMask:NSEventMaskAny
                untilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]
                inMode:NSDefaultRunLoopMode dequeue:YES];
            if (event)
                [NSApp sendEvent:event];
            [NSApp updateWindows];
        }

        [child release];
        [view release];
        [window close];
        [window release];
        printf("NATIVE_BROWSER_HOST completed=%d\n", done);
        return done ? 0 : 1;
    }
}
