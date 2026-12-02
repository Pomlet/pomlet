#import <AppKit/AppKit.h>
#import <OpenGL/OpenGL.h>
#import <OpenGL/gl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef void *PomletCGLWindowRef;
extern PomletCGLWindowRef CGLGetWindow(void *nativeWindow);
extern CGLError CGLContextMakeCurrentAndAttachToWindow(CGLContextObj, PomletCGLWindowRef);
extern void CGLDestroyWindow(PomletCGLWindowRef);

@interface NSObject (PomletBackendChild)
- (id)platformWindow;
- (id)createSubWindowWithFrame:(CGRect)frame;
- (void *)nativeWindow;
@end

@interface RetentionWindow : NSWindow
@end

@implementation RetentionWindow
- (BOOL)canBecomeKeyWindow { return NO; }
- (BOOL)canBecomeMainWindow { return NO; }
@end

@interface Controller : NSObject {
    NSWindow *_window;
    id _child;
    CGLContextObj _context;
    PomletCGLWindowRef _drawable;
    CGRect _frame;
    const char *_path;
    long _offset;
}
- (id)initWithWindow:(NSWindow *)window commands:(const char *)path;
- (void)poll:(NSTimer *)timer;
@end

static void requireCGL(BOOL success, const char *operation, CGLError status) {
    if (!success) {
        fprintf(stderr, "CHILD error=%s status=%d\n", operation, status);
        exit(3);
    }
}

@implementation Controller
- (id)initWithWindow:(NSWindow *)window commands:(const char *)path {
    self = [super init];
    if (self) {
        _window = [window retain];
        _path = path;
    }
    return self;
}

- (void)paint {
    CGLError status = CGLContextMakeCurrentAndAttachToWindow(_context, _drawable);
    requireCGL(status == kCGLNoError, "bind", status);

    int width = _frame.size.width;
    int height = _frame.size.height;
    glDisable(GL_SCISSOR_TEST);
    glClearColor(1, 0, 0, 1);
    glClear(GL_COLOR_BUFFER_BIT);

    glEnable(GL_SCISSOR_TEST);
    glScissor(width / 3, 0, width / 3, height);
    glClearColor(0, 1, 0, 1);
    glClear(GL_COLOR_BUFFER_BIT);
    glScissor(2 * width / 3, 0, width - 2 * width / 3, height);
    glClearColor(0, 0, 1, 1);
    glClear(GL_COLOR_BUFFER_BIT);
    glDisable(GL_SCISSOR_TEST);

    CGLError flush = CGLFlushDrawable(_context);
    requireCGL(flush == kCGLNoError, "flush", flush);
    fprintf(stderr, "CHILD painted size=%dx%d flush=%d\n", width, height, flush);
    fflush(stderr);
}

- (void)createChild {
    requireCGL(_child == nil, "duplicate-create", kCGLBadState);
    _frame = CGRectMake(50, 100, 240, 180);
    _child = [[[_window platformWindow] createSubWindowWithFrame:_frame] retain];
    requireCGL(_child != nil && [_child nativeWindow] != NULL, "child", kCGLBadWindow);

    CGLPixelFormatObj format = NULL;
    CGLPixelFormatAttribute attributes[] = {0};
    GLint count = 0;
    CGLError chosen = CGLChoosePixelFormat(attributes, &format, &count);
    requireCGL(chosen == kCGLNoError && format != NULL && count > 0, "pixel-format", chosen);
    CGLError created = CGLCreateContext(format, NULL, &_context);
    CGLReleasePixelFormat(format);
    requireCGL(created == kCGLNoError && _context != NULL, "context", created);

    _drawable = CGLGetWindow([_child nativeWindow]);
    requireCGL(_drawable != NULL, "drawable", kCGLBadWindow);
    fprintf(stderr, "CHILD created xid=0x%lx chosen=%d created=%d\n",
            (unsigned long)[_child nativeWindow], chosen, created);
    [self paint];
}

- (void)poll:(NSTimer *)timer {
    FILE *file = fopen(_path, "r");
    if (!file)
        return;

    fseek(file, _offset, SEEK_SET);
    char line[64];
    while (fgets(line, sizeof(line), file)) {
        if (!strcmp(line, "create\n")) {
            [self createChild];
        } else if (!strcmp(line, "grow\n") || !strcmp(line, "shrink\n")) {
            requireCGL(_child != nil, "resize-before-create", kCGLBadWindow);
            BOOL grow = !strcmp(line, "grow\n");
            _frame.size = grow ? CGSizeMake(400, 240) : CGSizeMake(180, 120);
            [_child setFrame:_frame];
            fprintf(stderr, "CHILD resized size=%.0fx%.0f pending-paint=1\n",
                    _frame.size.width, _frame.size.height);
            fflush(stderr);
        } else if (!strcmp(line, "paint\n")) {
            [self paint];
        } else if (!strcmp(line, "quit\n")) {
            [NSApp terminate:nil];
        }
    }
    _offset = ftell(file);
    fclose(file);
}

- (void)dealloc {
    CGLSetCurrentContext(NULL);
    if (_drawable)
        CGLDestroyWindow(_drawable);
    if (_context)
        CGLReleaseContext(_context);
    [_child release];
    [_window release];
    [super dealloc];
}
@end

int main(int argc, char **argv) {
    if (argc != 2)
        return 2;

    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    [NSApplication sharedApplication];
    NSWindow *window = [[RetentionWindow alloc] initWithContentRect:NSMakeRect(60, 60, 700, 500)
        styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    [window setTitle:@"PomletChildRetentionOracle"];
    [window setReleasedWhenClosed:NO];

    Controller *controller = [[Controller alloc] initWithWindow:window commands:argv[1]];
    [NSTimer scheduledTimerWithTimeInterval:.05 target:controller selector:@selector(poll:)
        userInfo:nil repeats:YES];
    [window orderFront:nil];
    fprintf(stderr, "CHILD ready title=PomletChildRetentionOracle\n");
    fflush(stderr);
    [NSApp run];

    [controller release];
    [window release];
    [pool drain];
    return 0;
}
