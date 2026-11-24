#import <AppKit/AppKit.h>
#import <CoreGraphics/CoreGraphics.h>
#include <assert.h>
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

// Existing Darling platform hooks; this fixture is not a native Cocoa oracle.
@interface NSWindow (OwnedExposePlatform)
- (id)platformWindow;
- (void)platformWindowExposed:(id)window inRect:(NSRect)rect;
@end
@interface NSObject (OwnedExposeBacking)
- (void)invalidateContextWithNewSize:(NSSize)size forceRebuild:(BOOL)force;
- (unsigned long)windowHandle;
@end

typedef struct _XDisplay Display;
static Display *(*ownedXOpenDisplay)(const char *name);
static int (*ownedXClearArea)(Display *display, unsigned long window, int x, int y,
                             unsigned width, unsigned height, int exposures);
static int (*ownedXSync)(Display *display, int discard);
static int (*ownedXCloseDisplay)(Display *display);

static void loadXFunctions(void) {
    ownedXOpenDisplay = dlsym(RTLD_DEFAULT, "XOpenDisplay");
    ownedXClearArea = dlsym(RTLD_DEFAULT, "XClearArea");
    ownedXSync = dlsym(RTLD_DEFAULT, "XSync");
    ownedXCloseDisplay = dlsym(RTLD_DEFAULT, "XCloseDisplay");
    assert(ownedXOpenDisplay && ownedXClearArea && ownedXSync && ownedXCloseDisplay);
}

@interface ExposePaintView : NSView
@property unsigned draws;
@end
@implementation ExposePaintView
- (void)drawRect:(NSRect)rect {
    (void)rect;
    self.draws++;
    CGContextRef context = [[NSGraphicsContext currentContext] CGContext];
    NSRect bounds = self.bounds;
    CGContextSetRGBFillColor(context, 0.2, 0.3, 0.4, 1);
    CGContextFillRect(context, bounds);
    CGContextSetRGBFillColor(context, 1, 0, 0, 1);
    CGContextFillRect(context, CGRectMake(0, 0, bounds.size.width / 3, bounds.size.height / 2));
    CGContextSetRGBFillColor(context, 0, 1, 0, 1);
    CGContextFillRect(context, CGRectMake(bounds.size.width * 2 / 3, bounds.size.height * 2 / 3,
                                        bounds.size.width / 3, bounds.size.height / 3));
    CGContextSetRGBFillColor(context, 0, 0, 1, 1);
    CGContextFillRect(context, CGRectMake(bounds.size.width / 3, bounds.size.height / 2,
                                        bounds.size.width / 6, bounds.size.height / 6));
}
@end

@interface ExposeObserver : NSObject
@property unsigned notifications;
@property NSRect rect;
@end
@implementation ExposeObserver
- (void)exposed:(NSNotification *)notification {
    self.notifications++;
    self.rect = [notification.userInfo[@"NSExposedRect"] rectValue];
}
@end

static void pump(NSWindow *window) {
    for (unsigned index = 0; index < 3; index++) {
        NSEvent *event = [NSApp nextEventMatchingMask:NSEventMaskAny
                untilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]
                inMode:NSDefaultRunLoopMode dequeue:YES];
        if (event)
            [NSApp sendEvent:event];
        [window displayIfNeeded];
    }
}

static NSWindow *makeWindow(NSSize size, CGFloat x) {
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(x, 10, size.width, size.height)
            styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed = NO;
    ExposePaintView *view = [[ExposePaintView alloc] initWithFrame:NSMakeRect(0, 0, size.width, size.height)];
    view.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    window.contentView = view;
    [view release];
    [window orderFront:nil];
    [window display];
    pump(window);
    return window;
}

static unsigned char *capture(NSWindow *window, NSSize expected, size_t *count) {
    CGContextRef context = [[window graphicsContext] CGContext];
    size_t width = CGBitmapContextGetWidth(context), height = CGBitmapContextGetHeight(context);
    size_t stride = CGBitmapContextGetBytesPerRow(context);
    const unsigned char *bytes = CGBitmapContextGetData(context);
    fprintf(stderr, "EXPOSE DIMENSIONS frame=%.0fx%.0f surface=%zux%zu stride=%zu\n",
            window.frame.size.width, window.frame.size.height, width, height, stride);
    assert(width == (size_t)expected.width && height == (size_t)expected.height);
    assert(bytes && stride >= width * 4);
    *count = width * height * 4;
    unsigned char *result = malloc(*count);
    assert(result);
    for (size_t y = 0; y < height; y++)
        memcpy(result + y * width * 4, bytes + y * stride, width * 4);
    return result;
}

static void requireFresh(NSWindow *window, NSSize size, const char *label) {
    NSWindow *fresh = makeWindow(size, 500);
    size_t actualCount, expectedCount;
    unsigned char *actual = capture(window, size, &actualCount);
    unsigned char *expected = capture(fresh, size, &expectedCount);
    assert(actualCount == expectedCount);
    unsigned differences = 0;
    for (size_t index = 0; index < actualCount; index++)
        differences += actual[index] != expected[index];
    fprintf(stderr, "EXPOSE PIXELS phase=%s differences=%u bytes=%zu\n", label, differences, actualCount);
    assert(differences == 0);
    free(actual);
    free(expected);
    [fresh close];
    [fresh release];
}

int main(void) {
    fprintf(stderr, "EXPOSE ENTER\n");
    @autoreleasepool {
        [NSApplication sharedApplication];
        fprintf(stderr, "EXPOSE APPLICATION READY\n");
        loadXFunctions();
        NSWindow *window = makeWindow(NSMakeSize(160, 100), 10);
        if (getenv("ORIEL_EXPOSE_OBSERVE")) {
            fprintf(stderr, "EXPOSE MAPPED OBSERVATION READY\n");
            usleep(2000000);
            pump(window);
        }
        NSSize sizes[] = {NSMakeSize(360, 220), NSMakeSize(180, 120)};
        for (unsigned index = 0; index < 2; index++) {
            NSRect frame = window.frame;
            frame.size = sizes[index];
            [window setFrame:frame display:YES];
            pump(window);
            requireFresh(window, sizes[index], index == 0 ? "grow" : "shrink");
        }

        ExposeObserver *observer = [ExposeObserver new];
        [[NSNotificationCenter defaultCenter] addObserver:observer selector:@selector(exposed:)
                name:NSWindowDidExposeNotification object:window];
        id platform = [window platformWindow];
        NSSize size = window.frame.size;
        [platform invalidateContextWithNewSize:size forceRebuild:YES];
        size_t blankCount;
        unsigned char *blank = capture(window, size, &blankCount);
        for (size_t index = 0; index < blankCount; index++)
            assert(blank[index] == 0);
        free(blank);
        unsigned initialDraws = [(ExposePaintView *)window.contentView draws];
        NSRect full = NSMakeRect(0, 0, size.width, size.height);
        [window platformWindowExposed:platform inRect:full];
        assert(observer.notifications == 1 && NSEqualRects(observer.rect, full));
        pump(window);
        requireFresh(window, size, "backing-loss-full-exposure");
        assert([(ExposePaintView *)window.contentView draws] > initialDraws);

        Display *display = ownedXOpenDisplay(NULL);
        assert(display);
        unsigned before = [(ExposePaintView *)window.contentView draws];
        ownedXClearArea(display, [platform windowHandle], 0, 0, (unsigned)size.width, (unsigned)size.height, 1);
        ownedXSync(display, 0);
        pump(window);
        requireFresh(window, size, "actual-XClearArea-exposure");
        assert([(ExposePaintView *)window.contentView draws] > before);

        before = [(ExposePaintView *)window.contentView draws];
        unsigned notifications = observer.notifications;
        ownedXClearArea(display, [platform windowHandle], 7, 11, 37, 29, 1);
        ownedXSync(display, 0);
        pump(window);
        assert(observer.notifications > notifications);
        assert(NSEqualRects(observer.rect, NSMakeRect(7, size.height - 11 - 29, 37, 29)));
        requireFresh(window, size, "actual-XClearArea-partial-exposure");
        assert([(ExposePaintView *)window.contentView draws] > before);
        ownedXCloseDisplay(display);

        [[NSNotificationCenter defaultCenter] removeObserver:observer];
        [observer release];
        [window close];
        [window release];
        fprintf(stderr, "WINDOW EXPOSE PIXELS PASS grow/shrink/backing-loss/XClearArea-full+partial/notifications\n");
    }
    return 0;
}
