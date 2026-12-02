#pragma once

#import <AppKit/AppKit.h>
#include <assert.h>
#include <dlfcn.h>
#include <stdint.h>

// Darling platform hooks, used only on the private 24-bit TrueColor Xvfb display.
@interface NSWindow (PomletX11Fixture)
- (id)platformWindow;
@end
@interface NSObject (PomletX11FixtureHandle)
- (unsigned long)windowHandle;
@end

static void X11WindowReadRGB(NSWindow *window, unsigned width, unsigned height, uint32_t *pixels) {
    void *(*openDisplay)(const char *) = dlsym(RTLD_DEFAULT, "XOpenDisplay");
    int (*syncDisplay)(void *, int) = dlsym(RTLD_DEFAULT, "XSync");
    void *(*getImage)(void *, unsigned long, int, int, unsigned, unsigned, unsigned long, int) = dlsym(RTLD_DEFAULT, "XGetImage");
    unsigned long (*getPixel)(void *, int, int) = dlsym(RTLD_DEFAULT, "XGetPixel");
    int (*destroyImage)(void *) = dlsym(RTLD_DEFAULT, "XDestroyImage");
    int (*closeDisplay)(void *) = dlsym(RTLD_DEFAULT, "XCloseDisplay");
    assert(openDisplay && syncDisplay && getImage && getPixel && destroyImage && closeDisplay);
    [window flushWindow];
    void *display = openDisplay(NULL);
    assert(display != NULL);
    syncDisplay(display, 0);
    void *image = getImage(display, [[window platformWindow] windowHandle], 0, 0, width, height, ~0UL, 2);
    assert(image != NULL);
    for (unsigned y = 0; y < height; y++) {
        for (unsigned x = 0; x < width; x++)
            pixels[y * width + x] = getPixel(image, x, y) & 0xffffff;
    }
    destroyImage(image);
    closeDisplay(display);
}
