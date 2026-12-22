// Giving an NSOpenGLContext a view does not change which context is current: a context made
// current before -setView: stays current, so GL calls after it reach the context and report its
// strings. The pixel format asks for the minimum policy, offline renderers and a transparent
// surface, and the GL functions are resolved through the OpenGL framework's bundle, as a GL
// loader does.
#import <AppKit/AppKit.h>
#import <OpenGL/OpenGL.h>
#include <OpenGL/gl.h>
#include <stdbool.h>
#include <stdio.h>

typedef const GLubyte *(*GetStringProc)(GLenum name);
typedef GLenum (*GetErrorProc)(void);

static bool checkProfile(NSView *view, NSOpenGLPixelFormatAttribute profile, const char *label) {
    NSOpenGLPixelFormatAttribute attributes[] = {
        NSOpenGLPFAMinimumPolicy, NSOpenGLPFAAllowOfflineRenderers, NSOpenGLPFAColorSize, 32,
        NSOpenGLPFAAlphaSize, 8, NSOpenGLPFADepthSize, 0, NSOpenGLPFAStencilSize, 0, NSOpenGLPFADoubleBuffer,
        NSOpenGLPFAOpenGLProfile, profile, 0,
    };
    NSOpenGLPixelFormat *format = [[NSOpenGLPixelFormat alloc] initWithAttributes:attributes];
    NSOpenGLContext *context = format ? [[NSOpenGLContext alloc] initWithFormat:format shareContext:nil] : nil;
    if (!context) {
        printf("%s: no context\n", label);
        return false;
    }

    GLint opacity = 0;
    CGLSetParameter(context.CGLContextObj, kCGLCPSurfaceOpacity, &opacity);
    [context update];
    [context makeCurrentContext];
    [context setView:view];
    bool stillCurrent = CGLGetCurrentContext() == context.CGLContextObj && NSOpenGLContext.currentContext == context;

    CFBundleRef bundle = CFBundleGetBundleWithIdentifier(CFSTR("com.apple.opengl"));
    GetStringProc getString = (GetStringProc)CFBundleGetFunctionPointerForName(bundle, CFSTR("glGetString"));
    GetErrorProc getError = (GetErrorProc)CFBundleGetFunctionPointerForName(bundle, CFSTR("glGetError"));
    if (!getString || !getError) {
        printf("%s: GL functions not found through the bundle\n", label);
        return false;
    }

    const char *glsl = (const char *)getString(GL_SHADING_LANGUAGE_VERSION);
    GLenum error = getError();
    const char *version = (const char *)getString(GL_VERSION);
    const char *renderer = (const char *)getString(GL_RENDERER);
    printf("%s: current=%d GLSL=[%s] error=%#x VERSION=[%s] RENDERER=[%s]\n", label, stillCurrent,
           glsl ? glsl : "(null)", error, version ? version : "(null)", renderer ? renderer : "(null)");

    [NSOpenGLContext clearCurrentContext];
    [context clearDrawable];
    return stillCurrent && glsl && version && renderer && error == GL_NO_ERROR;
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 320, 240)
                                                       styleMask:NSWindowStyleMaskTitled
                                                         backing:NSBackingStoreBuffered
                                                           defer:NO];
        [window orderFront:nil];

        bool passed = checkProfile(window.contentView, NSOpenGLProfileVersion4_1Core, "4.1 core");
        passed &= checkProfile(window.contentView, NSOpenGLProfileVersion3_2Core, "3.2 core");
        passed &= checkProfile(window.contentView, NSOpenGLProfileVersionLegacy, "legacy");

        [window close];
        return passed ? 0 : 1;
    }
}
