#include <OpenGL/OpenGL.h>
#include <OpenGL/CGLInternal.h>

#undef __APPLE__
#define __unix__ 1
#define EGL_NO_X11
#include <EGL/egl.h>
#include <X11/Xlib.h>
#include <X11/Xutil.h>
#define __APPLE__ 1

#include <assert.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>
#include <stdlib.h>
#undef assert
#define assert(check) do { if (!(check)) { fprintf(stderr, "OWNERSHIP prerequisite line=%d expression=%s\n", __LINE__, #check); fflush(stderr); exit(91); } } while (0)

static Display* secondary;
static CGLError secondary_registration;

static void* registerSecondary(void* ignored)
{
    (void) ignored;
    secondary_registration = CGLRegisterNativeDisplay(secondary);
    return NULL;
}

static int checkOriginal(CGLContextObj context, EGLDisplay owner, EGLContext native_context,
                         EGLSurface surface, const char* phase)
{
    // Restore using genuine EGL and the original handles before testing CGL.
    assert(eglMakeCurrent(owner, surface, surface, native_context));
    (void) eglGetError();
    CGLError make = CGLSetCurrentContext(context);
    EGLint make_error = eglGetError();
    CGLError swap = CGLFlushDrawable(context);
    EGLint swap_error = eglGetError();
    printf("CGL DISPLAY OWNERSHIP phase=%s make=%d make_error=0x%x swap=%d swap_error=0x%x owner_current=%d\n",
           phase, make, make_error, swap, swap_error, eglGetCurrentDisplay() == owner);
    fflush(stdout);

    return make == kCGLNoError && make_error == EGL_SUCCESS &&
           swap == kCGLNoError && swap_error == EGL_SUCCESS;
}

int main(int argc, char** argv)
{
    fprintf(stderr, "OWNERSHIP start\n");
    alarm(15);
    int close_secondary = argc == 2 && strcmp(argv[1], "--close-secondary") == 0;
    assert(argc == 1 || close_secondary);
    assert(XInitThreads());
    Display* primary = XOpenDisplay(NULL);
    secondary = XOpenDisplay(NULL);
    assert(primary && secondary && primary != secondary);
    assert(CGLRegisterNativeDisplay(primary) == kCGLNoError);

    EGLDisplay owner = eglGetDisplay((EGLNativeDisplayType) primary);
    assert(owner != EGL_NO_DISPLAY);
    EGLConfig config;
    EGLint configurations = 0, visual_id = 0;
    const EGLint choices[] = {EGL_RED_SIZE, 1, EGL_GREEN_SIZE, 1, EGL_BLUE_SIZE, 1, EGL_NONE};
    assert(eglChooseConfig(owner, choices, &config, 1, &configurations) && configurations == 1);
    assert(eglGetConfigAttrib(owner, config, EGL_NATIVE_VISUAL_ID, &visual_id));

    XVisualInfo requested = {.visualid = (VisualID) visual_id};
    int visual_count = 0;
    XVisualInfo* visual = XGetVisualInfo(primary, VisualIDMask, &requested, &visual_count);
    assert(visual && visual_count > 0);
    Colormap colormap = XCreateColormap(primary, RootWindow(primary, visual->screen), visual->visual, AllocNone);
    XSetWindowAttributes attributes = {.colormap = colormap, .border_pixel = 0};
    Window window = XCreateWindow(primary, RootWindow(primary, visual->screen), 0, 0, 16, 16, 0,
                                  visual->depth, InputOutput, visual->visual, CWColormap | CWBorderPixel, &attributes);
    assert(window);
    XWindowAttributes actual;
    assert(XGetWindowAttributes(primary, window, &actual) && actual.map_state == IsUnmapped);

    CGLWindowRef drawable = CGLGetWindow((void*) (uintptr_t) window);
    assert(drawable);
    const CGLPixelFormatAttribute format_attributes[] = {0};
    CGLPixelFormatObj format = NULL;
    GLint formats = 0;
    CGLContextObj context = NULL;
    assert(CGLChoosePixelFormat(format_attributes, &format, &formats) == kCGLNoError);
    assert(CGLCreateContext(format, NULL, &context) == kCGLNoError);
    assert(CGLContextMakeCurrentAndAttachToWindow(context, drawable) == kCGLNoError);
    assert(eglGetError() == EGL_SUCCESS);
    EGLContext native_context = eglGetCurrentContext();
    EGLSurface surface = eglGetCurrentSurface(EGL_DRAW);
    assert(native_context != EGL_NO_CONTEXT && surface != EGL_NO_SURFACE);
    assert(checkOriginal(context, owner, native_context, surface, "before-secondary"));

    pthread_t worker;
    assert(pthread_create(&worker, NULL, registerSecondary, NULL) == 0);
    assert(pthread_join(worker, NULL) == 0);
    assert(secondary_registration == kCGLNoError);
    int intact = checkOriginal(context, owner, native_context, surface, "after-secondary");
    if (close_secondary)
    {
        XCloseDisplay(secondary);
        secondary = NULL;
        intact &= checkOriginal(context, owner, native_context, surface, "after-secondary-close");
    }

    // Recover the old implementation's global before destroying our own handles.
    assert(CGLRegisterNativeDisplay(primary) == kCGLNoError);
    assert(CGLSetCurrentContext(NULL) == kCGLNoError);
    CGLDestroyContext(context);
    CGLDestroyWindow(drawable);
    CGLDestroyPixelFormat(format);
    XDestroyWindow(primary, window);
    XFreeColormap(primary, colormap);
    XFree(visual);
    if (secondary)
        XCloseDisplay(secondary);
    XCloseDisplay(primary);

    printf("CGL DISPLAY OWNERSHIP %s unmapped=1\n", intact ? "PASS" : "RED");
    fflush(stdout);
    return intact ? 0 : 21;
}
