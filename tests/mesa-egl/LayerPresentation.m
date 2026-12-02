#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#import <QuartzCore/CALayerContext.h>
#import <CoreGraphics/CGSubWindow.h>
#import <OpenGL/gl.h>
#include <unistd.h>
#include <stdio.h>
#include <dlfcn.h>

@interface NSWindow (PresentationTest)
- (CGSubWindow *)_createSubWindowWithFrame:(CGRect)frame;
@end

static CGImageRef solidImage(CGFloat red, CGFloat green) {
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef bitmap = CGBitmapContextCreate(NULL, 16, 16, 8, 64, space,
        kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
    CGContextSetRGBFillColor(bitmap, red, green, 0, 1);
    CGContextFillRect(bitmap, CGRectMake(0, 0, 16, 16));
    CGImageRef image = CGBitmapContextCreateImage(bitmap);
    CGContextRelease(bitmap);
    CGColorSpaceRelease(space);
    return image;
}

static BOOL waitFor(NSString *path) {
    for (NSUInteger attempt = 0; attempt < 1000; attempt++) {
        if ([[NSFileManager defaultManager] fileExistsAtPath:path])
            return YES;
        usleep(10000);
    }
    return NO;
}

static void logPixels(const char *stage, GLenum buffer) {
    glReadBuffer(buffer);
    uint8_t red[4], green[4];
    glReadPixels(8, 8, 1, 1, GL_RGBA, GL_UNSIGNED_BYTE, red);
    glReadPixels(24, 8, 1, 1, GL_RGBA, GL_UNSIGNED_BYTE, green);
    fprintf(stderr, "PRESENTATION %s buffer=%u red=%u,%u,%u,%u green=%u,%u,%u,%u error=%u\n",
            stage, buffer, red[0], red[1], red[2], red[3],
            green[0], green[1], green[2], green[3], glGetError());
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    [NSApplication sharedApplication];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 32, 16)
        styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    window.title = @"pomlet-presentation-fixture";
    window.releasedWhenClosed = NO;
    [window orderFront:nil];
    CALayerContext *context = [[CALayerContext alloc] initWithFrame:CGRectMake(0, 0, 32, 16)];
    CGSubWindow *subwindow = [window _createSubWindowWithFrame:CGRectMake(0, 0, 32, 16)];
    [context setSubwindow:subwindow];
    CALayer *root = [CALayer layer];
    root.frame = CGRectMake(0, 0, 32, 16);
    root.anchorPoint = CGPointZero;
    root.position = CGPointZero;
    for (NSUInteger index = 0; index < 2; index++) {
        CALayer *child = [CALayer layer];
        child.frame = CGRectMake(index * 16, 0, 16, 16);
        child.anchorPoint = CGPointZero;
        child.position = CGPointMake(index * 16, 0);
        CGImageRef image = solidImage(index == 0, index != 0);
        child.contents = (id)image;
        CGImageRelease(image);
        [root addSublayer:child];
    }
    [context setLayer:root];
    [CATransaction commit];
    [context render];
    glFinish();
    GLint drawBuffer = 0, framebuffer = 0, doubleBuffer = 0;
    glGetIntegerv(GL_DRAW_BUFFER, &drawBuffer);
    glGetIntegerv(0x8ca6, &framebuffer);
    glGetIntegerv(GL_DOUBLEBUFFER, &doubleBuffer);
    fprintf(stderr, "PRESENTATION GL version=%s renderer=%s drawBuffer=%x framebuffer=%d doubleBuffer=%d\n",
            glGetString(GL_VERSION), glGetString(GL_RENDERER), drawBuffer, framebuffer, doubleBuffer);
    fprintf(stderr, "PRESENTATION DRAWABLE context=%p nativeWindow=%p\n", context, [subwindow nativeWindow]);
    logPixels("before", GL_BACK);
    logPixels("before", GL_FRONT);
    fputs("PRESENTATION BEFORE READY\n", stderr);
    fflush(stderr);
    if (!waitFor(@"/private/tmp/pomlet-presentation-flush"))
        return 21;
    void *egl = dlopen("/usr/lib/native/libEGL.dylib", RTLD_NOW);
    void *(*getDisplay)(void) = dlsym(egl, "eglGetCurrentDisplay");
    void *(*getSurface)(int) = dlsym(egl, "eglGetCurrentSurface");
    int (*getError)(void) = dlsym(egl, "eglGetError");
    unsigned (*swapBuffers)(void *, void *) = dlsym(egl, "eglSwapBuffers");
    if (egl == NULL || getDisplay == NULL || getSurface == NULL || getError == NULL || swapBuffers == NULL)
        return 23;
    fprintf(stderr, "PRESENTATION EGL display=%p drawSurface=%p readSurface=%p beforeError=%x CGLFlush=%p\n",
            getDisplay(), getSurface(0x3059), getSurface(0x305a), getError(), dlsym(RTLD_DEFAULT, "CGLFlushDrawable"));
    void *flushFunction = dlsym(RTLD_DEFAULT, "CGLFlushDrawable");
    Dl_info location = {0};
    dladdr(flushFunction, &location);
    unsigned char *code = flushFunction;
    fprintf(stderr, "PRESENTATION CGLFlush origin=%s symbol=%s code=%02x,%02x,%02x,%02x,%02x,%02x,%02x,%02x\n",
            location.dli_fname, location.dli_sname, code[0], code[1], code[2], code[3], code[4], code[5], code[6], code[7]);
    unsigned (*querySurface)(void *, void *, int, int *) = dlsym(egl, "eglQuerySurface");
    const int attributes[] = {0x3057, 0x3056, 0x3086, 0x3093};
    for (unsigned index = 0; index < 4; index++) {
        int value = -1;
        unsigned result = querySurface(getDisplay(), getSurface(0x3059), attributes[index], &value);
        fprintf(stderr, "PRESENTATION EGL surfaceAttribute=%x value=%x result=%u error=%x\n",
                attributes[index], value, result, getError());
    }
    [context flush];
    logPixels("afterCGL", GL_BACK);
    logPixels("afterCGL", GL_FRONT);
    fprintf(stderr, "PRESENTATION EGL afterCGLFlushError=%x\n", getError());
    if (getenv("POMLET_PRESENT_DIRECT_SWAP") != NULL) {
        unsigned swapped = swapBuffers(getDisplay(), getSurface(0x3059));
        fprintf(stderr, "PRESENTATION EGL directSwap=%u afterDirectError=%x\n", swapped, getError());
    }
    glFinish();
    logPixels("after", GL_BACK);
    logPixels("after", GL_FRONT);
    fputs("PRESENTATION AFTER READY\n", stderr);
    fflush(stderr);
    if (!waitFor(@"/private/tmp/pomlet-presentation-finish"))
        return 22;
    [context invalidate];
    [context setLayer:nil];
    [context release];
    [window orderOut:nil];
    [window close];
    [window release];
    [pool drain];
    return 0;
}
