#import <AppKit/AppKit.h>
#include <X11/Xutil.h>
#include <assert.h>
#include <dlfcn.h>
#include <stdio.h>
#include <unistd.h>

// Owned backend component test; not a native Cocoa implementation oracle.
@interface NSWindow (OwnedSizeHints)
- (id)platformWindow;
@end
@interface NSObject (OwnedSizeHintsBackend)
+ (id)currentDisplay;
- (unsigned long)windowHandle;
@end

@interface OwnedX11Display : NSObject
- (Display *)display;
@end

int main(void) {
    @autoreleasepool {
        (void)[NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 580, 672)
            styleMask:NSBorderlessWindowMask backing:NSBackingStoreBuffered defer:NO];
        id platform = [window platformWindow];
        Display *display = [(OwnedX11Display *)[NSClassFromString(@"X11Display") currentDisplay] display];
        Window handle = [platform windowHandle];
        assert(display && handle);

        Status (*getHints)(Display *, Window, XSizeHints *, long *) = dlsym(RTLD_DEFAULT, "XGetWMNormalHints");
        Status (*getGeometry)(Display *, Drawable, Window *, int *, int *, unsigned *, unsigned *, unsigned *, unsigned *) = dlsym(RTLD_DEFAULT, "XGetGeometry");
        assert(getHints && getGeometry);

        const NSSize sizes[] = {{580, 672}, {1064, 900}, {580, 672}};
        for (unsigned index = 0; index < 3; index++) {
            NSRect frame = [window frame];
            frame.size = sizes[index];
            [window setFrame:frame display:NO];

            XSizeHints hints = {0};
            long supplied = 0;
            assert(getHints(display, handle, &hints, &supplied));
            printf("X11 SIZE HINTS case=%u min=%dx%d max=%dx%d\n", index,
                hints.min_width, hints.min_height, hints.max_width, hints.max_height);
            fflush(stdout);
            assert((hints.flags & (PMinSize | PMaxSize)) == (PMinSize | PMaxSize));
            assert(hints.min_width == sizes[index].width && hints.max_width == sizes[index].width);
            assert(hints.min_height == sizes[index].height && hints.max_height == sizes[index].height);

            Window root;
            int x, y;
            unsigned width, height, border, depth;
            BOOL matched = NO;
            for (unsigned attempt = 0; attempt < 100; attempt++) {
                assert(getGeometry(display, handle, &root, &x, &y, &width, &height, &border, &depth));
                if (width == sizes[index].width && height == sizes[index].height) {
                    matched = YES;
                    break;
                }
                usleep(10000);
            }
            printf("X11 SIZE GEOMETRY case=%u actual=%ux%u matched=%d\n", index, width, height, matched);
            fflush(stdout);
            assert(matched);
        }

        [window setStyleMask:NSWindowStyleMaskResizable];
        XSizeHints hints = {0};
        long supplied = 0;
        assert(getHints(display, handle, &hints, &supplied));
        assert((hints.flags & (PMinSize | PMaxSize)) == 0);

        [window setStyleMask:NSBorderlessWindowMask];
        assert(getHints(display, handle, &hints, &supplied));
        assert((hints.flags & (PMinSize | PMaxSize)) == (PMinSize | PMaxSize));
        assert(hints.min_width == 580 && hints.max_width == 580);
        assert(hints.min_height == 672 && hints.max_height == 672);
        [window close];
        [window release];
    }
    puts("X11 SIZE HINTS PASS fixed-grow-shrink geometry style-transitions");
    return 0;
}
