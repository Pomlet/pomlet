#import <AppKit/AppKit.h>
#include <X11/Xlib.h>
#include <dlfcn.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

@interface NSWindow (ResizeBackgroundFixture)
- (id)platformWindow;
@end
@interface OwnedBackgroundDisplay : NSObject
+ (id)currentDisplay;
- (Display *)display;
- (unsigned long)windowHandle;
@end

static Display *display;
static Window handle;
static int (*syncDisplay)(Display *, Bool);
static XImage *(*getImage)(Display *, Drawable, int, int, unsigned, unsigned, unsigned long, int);
static unsigned long (*getPixel)(XImage *, int, int);
static int (*destroyImage)(XImage *);
static int (*queryColor)(Display *, Colormap, XColor *);
static Colormap colormap;

static void check(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "X11 RESIZE BACKGROUND FAIL %s\n", message);
        exit(38);
    }
}

static void checkPixel(int x, int y, CGFloat red, CGFloat green, CGFloat blue) {
    syncDisplay(display, False);
    XImage *image = getImage(display, handle, x, y, 1, 1, AllPlanes, ZPixmap);
    check(image != NULL, "native window pixel is readable");
    XColor color = {.pixel = getPixel(image, 0, 0)};
    destroyImage(image);
    check(queryColor(display, colormap, &color), "native pixel color resolves");
    check(fabs(color.red / 65535.0 - red) < 0.01 &&
          fabs(color.green / 65535.0 - green) < 0.01 &&
          fabs(color.blue / 65535.0 - blue) < 0.01, "server paints the configured window background");
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 200, 100)
            styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
        window.releasedWhenClosed = NO;
        window.opaque = NO;
        window.backgroundColor = [NSColor colorWithDeviceRed:0.25 green:0.5 blue:0.75 alpha:1];
        display = [(OwnedBackgroundDisplay *)[NSClassFromString(@"X11Display") currentDisplay] display];
        handle = [(OwnedBackgroundDisplay *)[window platformWindow] windowHandle];
        syncDisplay = dlsym(RTLD_DEFAULT, "XSync");
        getImage = dlsym(RTLD_DEFAULT, "XGetImage");
        getPixel = dlsym(RTLD_DEFAULT, "XGetPixel");
        destroyImage = dlsym(RTLD_DEFAULT, "XDestroyImage");
        queryColor = dlsym(RTLD_DEFAULT, "XQueryColor");
        int (*mapWindow)(Display *, Window) = dlsym(RTLD_DEFAULT, "XMapWindow");
        int (*attributes)(Display *, Window, XWindowAttributes *) = dlsym(RTLD_DEFAULT, "XGetWindowAttributes");
        int (*clearArea)(Display *, Window, int, int, unsigned, unsigned, Bool) = dlsym(RTLD_DEFAULT, "XClearArea");
        check(syncDisplay && getImage && getPixel && destroyImage && queryColor &&
              mapWindow && attributes && clearArea, "native X11 entry points load");
        mapWindow(display, handle);
        XWindowAttributes state = {0};
        for (unsigned retry = 0; retry < 100; ++retry) {
            syncDisplay(display, False);
            check(attributes(display, handle, &state), "window geometry is readable");
            if (state.map_state == IsViewable)
                break;
            usleep(10000);
        }
        check(state.map_state == IsViewable, "native test window is viewable");
        // Let the compositor finish mapping before checking retained pixels.
        usleep(100000);
        colormap = state.colormap;
        clearArea(display, handle, 0, 0, 20, 20, False);
        checkPixel(3, 3, 0.25, 0.5, 0.75);
        window.backgroundColor = [NSColor colorWithDeviceRed:0.75 green:0.25 blue:0.5 alpha:1];
        clearArea(display, handle, 0, 0, 8, 8, False);
        checkPixel(3, 3, 0.75, 0.25, 0.5);
        checkPixel(15, 15, 0.25, 0.5, 0.75);
        window.backgroundColor = [NSColor clearColor];
        clearArea(display, handle, 0, 0, 20, 20, False);
        checkPixel(3, 3, 0.75, 0.25, 0.5);
        checkPixel(15, 15, 0.25, 0.5, 0.75);
        [window close];
        [window release];
        puts("X11 RESIZE BACKGROUND PASS server fill, color changes, retained pixels and transparent windows");
    }
    return 0;
}
