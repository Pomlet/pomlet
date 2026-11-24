#import <Foundation/Foundation.h>
#import <OpenGL/CGLInternal.h>
#import <objc/objc-internal.h>

#undef __APPLE__
#define __unix__ 1
#define EGL_NO_X11
#include <EGL/egl.h>
#include <X11/Xlib.h>
#include <X11/Xutil.h>
#define __APPLE__ 1

#include <assert.h>
#include <stdlib.h>
#undef assert
#define assert(check) do { if (!(check)) { fprintf(stderr, "OWNERSHIP prerequisite line=%d expression=%s\n", __LINE__, #check); fflush(stderr); exit(91); } } while (0)
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <unistd.h>

static unsigned deaths, box_deaths, death_stage, stage;

@interface NativeDisplayOwner : NSObject {
@public
    Display* display;
    CGLNativeDisplayRegistration registration;
}
@end

@implementation NativeDisplayOwner
- (instancetype)init
{
    self = [super init];
    if (self) {
        display = XOpenDisplay(NULL);
        assert(display);
    }
    return self;
}

- (void)dealloc
{
    assert(CGLCloseNativeDisplay(registration) == kCGLNoError);
    CGLUnregisterNativeDisplay(registration);
    XCloseDisplay(display);
    deaths++;
    death_stage = stage;
    [super dealloc];
}
@end

struct WeakOwner {
    id value;
};

static void* acquireOwner(void* info)
{
    return objc_loadWeakRetained(&((struct WeakOwner*) info)->value);
}

static void releaseOwner(void* owner)
{
    [(id) owner release];
}

static void destroyInfo(void* info)
{
    objc_destroyWeak(&((struct WeakOwner*) info)->value);
    free(info);
    box_deaths++;
}

static void registerOwner(NativeDisplayOwner* owner)
{
    if (owner->registration) {
        CGLUnregisterNativeDisplay(owner->registration);
        owner->registration = NULL;
    }
    struct WeakOwner* box = calloc(1, sizeof(*box));
    assert(box && objc_initWeak(&box->value, owner));
    const CGLNativeDisplayOwnerCallbacks callbacks = {acquireOwner, releaseOwner, destroyInfo};
    assert(CGLRegisterNativeDisplayWithOwner(owner->display, box, &callbacks,
                                             &owner->registration) == kCGLNoError);
}

static Window createUnmappedWindow(Display* display)
{
    EGLDisplay egl = eglGetDisplay((EGLNativeDisplayType) display);
    const EGLint choices[] = {EGL_RED_SIZE, 1, EGL_GREEN_SIZE, 1, EGL_BLUE_SIZE, 1, EGL_NONE};
    EGLConfig config;
    EGLint count = 0, visual_id = 0;
    assert(eglChooseConfig(egl, choices, &config, 1, &count) && count == 1);
    assert(eglGetConfigAttrib(egl, config, EGL_NATIVE_VISUAL_ID, &visual_id));
    XVisualInfo requested = {.visualid = (VisualID) visual_id};
    int visual_count = 0;
    XVisualInfo* visual = XGetVisualInfo(display, VisualIDMask, &requested, &visual_count);
    assert(visual && visual_count);
    Colormap colormap = XCreateColormap(display, RootWindow(display, visual->screen), visual->visual, AllocNone);
    XSetWindowAttributes attributes = {.colormap = colormap, .border_pixel = 0};
    Window window = XCreateWindow(display, RootWindow(display, visual->screen), 0, 0, 16, 16, 0,
                                  visual->depth, InputOutput, visual->visual, CWColormap | CWBorderPixel, &attributes);
    XFree(visual);
    XWindowAttributes actual;
    assert(window && XGetWindowAttributes(display, window, &actual) && actual.map_state == IsUnmapped);
    // The owner closes this entire private connection after its GPU leases retire.
    return window;
}

struct ShareControl {
    CGLContextObj original;
    NativeDisplayOwner* secondary;
};

static void* createSharedOnWorker(void* argument)
{
    NSAutoreleasePool* pool = [NSAutoreleasePool new];
    struct ShareControl* control = argument;
    registerOwner(control->secondary);
    CGLContextObj shared = NULL;
    assert(CGLCreateContext(NULL, control->original, &shared) == kCGLNoError && shared);
    assert(eglQueryAPI() == EGL_OPENGL_API);
    CGLReleaseContext(shared);
    [pool drain];
    return NULL;
}

int main(void)
{
    fprintf(stderr, "OWNERSHIP OwnerLifetime start\n");
    alarm(15);
    assert(XInitThreads());
    NSAutoreleasePool* pool = [NSAutoreleasePool new];

    NativeDisplayOwner* bare = [NativeDisplayOwner new];
    CGLNativeDisplayRegistration untouched = (void*) (uintptr_t) 1;
    CGLNativeDisplayOwnerCallbacks invalid = {0};
    assert(CGLRegisterNativeDisplayWithOwner(bare->display, NULL, &invalid, &untouched) == kCGLBadAddress);
    assert(untouched == (void*) (uintptr_t) 1);
    registerOwner(bare);
    [bare release];
    assert(deaths == 1); // bare registration/TLS must not retain its owner
    CGLContextObj unavailable = (void*) (uintptr_t) 1;
    assert(CGLCreateContext(NULL, NULL, &unavailable) == kCGLBadConnection);
    assert(unavailable == (void*) (uintptr_t) 1);

    NativeDisplayOwner* primary = [NativeDisplayOwner new];
    registerOwner(primary);
    Window xid = createUnmappedWindow(primary->display);
    CGLWindowRef window = CGLGetWindow((void*) (uintptr_t) xid);
    assert(window);
    assert(CGLCloseNativeDisplay(primary->registration) == kCGLBadState);
    CGLContextObj context = NULL;
    assert(CGLCreateContext(NULL, NULL, &context) == kCGLNoError);
    assert(CGLContextMakeCurrentAndAttachToWindow(context, window) == kCGLNoError);
    assert(eglGetError() == EGL_SUCCESS);

    NativeDisplayOwner* secondary = [NativeDisplayOwner new];
    struct ShareControl control = {context, secondary};
    pthread_t worker;
    assert(pthread_create(&worker, NULL, createSharedOnWorker, &control) == 0);
    assert(pthread_join(worker, NULL) == 0);
    registerOwner(secondary);
    Window other_xid = createUnmappedWindow(secondary->display);
    CGLContextObj late = NULL;
    assert(CGLCreateContextForWindow(window, NULL, &late) == kCGLNoError);
    assert(CGLContextMakeCurrentAndAttachToWindow(late, window) == kCGLNoError);
    assert(eglGetError() == EGL_SUCCESS);
    assert(CGLSetCurrentContext(context) == kCGLNoError);
    CGLReleaseContext(late);

    CGLWindowRef other = CGLGetWindow((void*) (uintptr_t) other_xid);
    assert(other);
    assert(CGLContextMakeCurrentAndAttachToWindow(context, other) == kCGLBadConnection);
    assert(CGLGetCurrentContext() == context);
    assert(CGLFlushDrawable(context) == kCGLNoError && eglGetError() == EGL_SUCCESS);
    CGLDestroyWindow(other);
    [secondary release];
    assert(deaths == 2);

    [primary release];
    assert(deaths == 2); // context and original window still hold their native owner
    assert(CGLSetCurrentContext(NULL) == kCGLNoError);
    stage = 1;
    CGLReleaseContext(context);
    assert(deaths == 2); // window lease independently survives
    stage = 2;
    CGLDestroyWindow(window);
    assert(deaths == 3 && death_stage == 2);

    [pool drain];
    printf("CGL OWNER LIFETIME PASS deaths=%u info_destroyed=%u no_cycle=1 cross_thread_share=1 mismatch=1 unmapped=1\n",
           deaths, box_deaths);
    return 0;
}
