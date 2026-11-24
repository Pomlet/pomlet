#import <AppKit/AppKit.h>
#import <OpenGL/gl.h>
#import <objc/runtime.h>
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>

static IMP originalRender;
static unsigned expectedWidth;
static void (*readPixels)(GLint, GLint, GLsizei, GLsizei, GLenum, GLenum, GLvoid *);

static void check(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "RESIZE PRESENTATION FAIL %s\n", message);
        exit(32);
    }
}

// Observe the actual GPU upload before swapping. CPU backing pixels alone do
// not detect an EGL drawable that still has its previous dimensions.
static void render(id receiver, SEL selector, id surface) {
    ((void(*)(id, SEL, id))originalRender)(receiver, selector, surface);
    unsigned char pixel[4] = {0};
    readPixels(expectedWidth - 2, 100, 1, 1, GL_RGBA, GL_UNSIGNED_BYTE, pixel);
    fprintf(stderr, "RESIZE PRESENTATION width=%u edge=%u,%u,%u,%u\n",
            expectedWidth, pixel[0], pixel[1], pixel[2], pixel[3]);
    check(pixel[0] > 250 && pixel[1] > 250 && pixel[2] > 250 && pixel[3] > 250,
          "first resized GPU frame contains the freshly painted right edge");
}

static void paint(NSWindow *window, unsigned width) {
    CGContextRef context = window.graphicsContext.CGContext;
    check(CGBitmapContextGetWidth(context) == width, "CPU backing follows window size");
    CGContextSetRGBFillColor(context, 1, 1, 1, 1);
    CGContextFillRect(context, CGRectMake(0, 0, width, 200));
    expectedWidth = width;
    [window flushWindow];
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        readPixels = dlsym(RTLD_DEFAULT, "glReadPixels");
        check(readPixels != NULL, "native presentation functions are loaded");
        Method method = class_getInstanceMethod(NSClassFromString(@"CAWindowOpenGLContext"),
                                               sel_registerName("renderSurface:"));
        check(method != NULL, "window presentation entry point exists");
        originalRender = method_setImplementation(method, (IMP)render);

        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 525, 200)
                styleMask:0 backing:NSBackingStoreBuffered defer:NO];
        window.releasedWhenClosed = NO;
        paint(window, 525);
        [window setFrame:NSMakeRect(0, 0, 786, 200) display:NO];
        paint(window, 786);
        [window setFrame:NSMakeRect(0, 0, 360, 200) display:NO];
        paint(window, 360);
        [window close];
        [window release];
        puts("RESIZE PRESENTATION PASS first GPU frames after grow and shrink");
    }
}
