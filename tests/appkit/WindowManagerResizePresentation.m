// A window that grows after its first frame has to show the new rows. Mesa's software X11
// EGL clamped every upload to the height its surface had when it was created, so through the non-SHM
// fallback Darling always takes the area a window grew by stayed black (Word's sign-in window).
// Reads the X server's pixels of the window, not GL's, below the original height.
// usage: run under an X11 window manager (the Word profile's private Weston desktop), e.g.
//        DISPLAY=:1 WindowManagerResizePresentation
#import <AppKit/AppKit.h>
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>

@interface NSWindow (OwnedResizePlatform)
- (id)platformWindow;
@end
@interface NSObject (OwnedResizeHandle)
- (unsigned long)windowHandle;
@end

// Only the leading members of Xlib's XImage are read.
typedef struct {
    int width, height, xoffset, format;
    unsigned char *data;
} XImagePrefix;
typedef struct _XDisplay Display;
static Display *(*ownedXOpenDisplay)(const char *name);
static XImagePrefix *(*ownedXGetImage)(Display *display, unsigned long drawable, int x, int y, unsigned width,
                                       unsigned height, unsigned long planes, int format);
static int (*ownedXCloseDisplay)(Display *display);

static void expect(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "WM RESIZE PRESENTATION FAIL %s\n", message);
        exit(1);
    }
}

static void spin(NSTimeInterval seconds) {
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]];
}

// The window background is light gray; an area nothing was uploaded to reads back black.
static BOOL painted(Display *display, unsigned long window, int x, int y) {
    XImagePrefix *image = ownedXGetImage(display, window, x, y, 1, 1, ~0UL, 2 /* ZPixmap */);
    expect(image != NULL, "the window's pixels can be read");
    unsigned char *p = image->data;
    fprintf(stderr, "WM RESIZE PRESENTATION pixel %d,%d = %u,%u,%u\n", x, y, p[0], p[1], p[2]);
    return p[0] > 100 && p[1] > 100 && p[2] > 100;
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        // The X11 API is resolved after NSApplication loaded the backend; see docs/appkit-window-exposure.md.
        ownedXOpenDisplay = dlsym(RTLD_DEFAULT, "XOpenDisplay");
        ownedXGetImage = dlsym(RTLD_DEFAULT, "XGetImage");
        ownedXCloseDisplay = dlsym(RTLD_DEFAULT, "XCloseDisplay");
        expect(ownedXOpenDisplay && ownedXGetImage && ownedXCloseDisplay, "the X11 API is loaded");
        Display *observer = ownedXOpenDisplay(NULL);
        expect(observer != NULL, "a second X connection opens");

        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(100, 100, 400, 300)
                                                       styleMask:NSWindowStyleMaskTitled
                                                         backing:NSBackingStoreBuffered
                                                           defer:NO];
        window.releasedWhenClosed = NO;
        [window makeKeyAndOrderFront:nil];
        spin(1.5);
        unsigned long handle = [[window platformWindow] windowHandle];
        NSRect frame = window.frame;
        expect(painted(observer, handle, 20, (int)frame.size.height - 10), "the mapped window shows its background");

        frame.size.height += 140;
        frame.origin.y -= 140;
        [window setFrame:frame display:YES];
        spin(1.5);
        expect(painted(observer, handle, 20, (int)frame.size.height - 10), "the area the window grew by is presented");

        [window close];
        [window release];
        ownedXCloseDisplay(observer);
        puts("WM RESIZE PRESENTATION PASS the grown area is presented");
    }
    return 0;
}
