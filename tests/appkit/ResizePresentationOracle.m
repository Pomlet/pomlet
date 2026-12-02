#import <AppKit/AppKit.h>
#include <stdio.h>
#include <string.h>
#include <time.h>
#include <sys/resource.h>

static unsigned long drawCount;
static BOOL resized;
static BOOL delayFirstResizedDraw;

static void timeline(const char *event, unsigned long operation)
{
    struct timespec monotonic = {0};
    struct rusage usage = {0};
    int wallStatus = clock_gettime(CLOCK_MONOTONIC_RAW, &monotonic);
    int cpuStatus = getrusage(RUSAGE_SELF, &usage);
    double wall = monotonic.tv_sec + monotonic.tv_nsec * 1e-9;
    double cpu = usage.ru_utime.tv_sec + usage.ru_utime.tv_usec * 1e-6 +
                 usage.ru_stime.tv_sec + usage.ru_stime.tv_usec * 1e-6;
    fprintf(stderr,
            "ORACLE_TIME event=%s operation=%lu phase=%s wall=%.9f cpu=%.9f clock_status=%d,%d\n",
            event, operation, resized ? "resized" : "initial", wall, cpu,
            wallStatus, cpuStatus);
    fflush(stderr);
}

@interface OracleWindow : NSWindow
@end

@implementation OracleWindow
- (BOOL)canBecomeKeyWindow { return NO; }
- (BOOL)canBecomeMainWindow { return NO; }
- (void)flushWindow
{
    static unsigned long calls[2];
    unsigned phase = resized ? 1 : 0;
    unsigned long operation = ++calls[phase];
    BOOL log = operation <= 16;
    if (log) timeline("flush-before", operation);
    @try {
        [super flushWindow];
    } @finally {
        if (log) timeline("flush-after", operation);
    }
}
@end

@interface BandsView : NSView
@end

@implementation BandsView
- (BOOL)isOpaque { return YES; }

- (void)drawRect:(NSRect)dirtyRect
{
    NSRect bounds = [self bounds];
    unsigned long operation = drawCount + 1;
    BOOL log = operation <= 32;
    if (log) timeline("draw-start", operation);
    if (resized && delayFirstResizedDraw) {
        delayFirstResizedDraw = NO;
        fprintf(stderr, "ORACLE pending phase=resized delay-ms=1500 bounds=%.0fx%.0f\n",
                NSWidth(bounds), NSHeight(bounds));
        fflush(stderr);
        [NSThread sleepForTimeInterval:1.5];
        fprintf(stderr, "ORACLE resume phase=resized\n");
        fflush(stderr);
    }

    if (log) timeline("draw-paint-start", operation);
    CGFloat first = NSWidth(bounds) / 3.0;
    CGFloat second = 2.0 * NSWidth(bounds) / 3.0;

    [[NSColor colorWithDeviceRed:1 green:0 blue:0 alpha:1] setFill];
    NSRectFill(NSMakeRect(0, 0, first, NSHeight(bounds)));

    [[NSColor colorWithDeviceRed:0 green:1 blue:0 alpha:1] setFill];
    NSRectFill(NSMakeRect(first, 0, second - first, NSHeight(bounds)));

    [[NSColor colorWithDeviceRed:0 green:0 blue:1 alpha:1] setFill];
    NSRectFill(NSMakeRect(second, 0, NSWidth(bounds) - second, NSHeight(bounds)));

    [[NSColor yellowColor] setFill];
    NSRectFill(NSMakeRect(0, NSMaxY(bounds) - 12, NSWidth(bounds), 12));
    [[NSColor magentaColor] setFill];
    NSRectFill(NSMakeRect(0, NSMinY(bounds), NSWidth(bounds), 12));

    if (log) timeline("draw-end", operation);
    fprintf(stderr, "ORACLE draw=%lu phase=%s bounds=%.0fx%.0f dirty=%.0f,%.0f %.0fx%.0f\n",
            ++drawCount, resized ? "resized" : "initial", NSWidth(bounds), NSHeight(bounds),
            dirtyRect.origin.x, dirtyRect.origin.y, NSWidth(dirtyRect), NSHeight(dirtyRect));
    fflush(stderr);
}
@end

@interface Controller : NSObject {
    NSWindow *_window;
    const char *_commandPath;
    long _commandOffset;
}
- (id)initWithWindow:(NSWindow *)window commandPath:(const char *)path;
- (void)poll:(NSTimer *)timer;
@end

@implementation Controller
- (id)initWithWindow:(NSWindow *)window commandPath:(const char *)path
{
    self = [super init];
    if (self) {
        _window = [window retain];
        _commandPath = path;
    }
    return self;
}

- (void)poll:(NSTimer *)timer
{
    FILE *commands = fopen(_commandPath, "r");
    if (!commands) return;

    fseek(commands, _commandOffset, SEEK_SET);
    char command[64];
    while (fgets(command, sizeof(command), commands)) {
        BOOL delayedResize = strcmp(command, "resize-delayed\n") == 0;
        if ((strcmp(command, "resize\n") == 0 || delayedResize) && !resized) {
            resized = YES;
            delayFirstResizedDraw = delayedResize;
            timeline("resize-request", 1);
            fprintf(stderr, "ORACLE request content=1516x966\n");
            fflush(stderr);
            [_window setContentSize:NSMakeSize(1516, 966)];
            timeline("resize-returned", 1);
            NSRect bounds = [[_window contentView] bounds];
            fprintf(stderr, "ORACLE returned content=%.0fx%.0f\n", NSWidth(bounds), NSHeight(bounds));
            fflush(stderr);
            [[_window contentView] setNeedsDisplay:YES];
            [_window displayIfNeeded];
        } else if (strcmp(command, "redraw\n") == 0) {
            [[_window contentView] setNeedsDisplay:YES];
        } else if (strcmp(command, "quit\n") == 0) {
            [NSApp terminate:nil];
        }
    }
    _commandOffset = ftell(commands);
    fclose(commands);
}

- (void)dealloc
{
    [_window release];
    [super dealloc];
}
@end

int main(int argc, const char **argv)
{
    if (argc != 2) {
        fprintf(stderr, "usage: ResizeOracle COMMAND_FILE (append resize, resize-delayed, redraw, or quit followed by newline)\n");
        return 2;
    }

    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    NSApplication *application = [NSApplication sharedApplication];
    NSWindow *window = [[OracleWindow alloc] initWithContentRect:NSMakeRect(80, 80, 681, 480)
            styleMask:NSWindowStyleMaskTitled
            backing:NSBackingStoreBuffered defer:NO];
    [window setTitle:@"PomletResizeOracle"];
    [window setReleasedWhenClosed:NO];

    BandsView *view = [[BandsView alloc] initWithFrame:NSMakeRect(0, 0, 681, 480)];
    [view setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
    [window setContentView:view];
    [view release];

    Controller *controller = [[Controller alloc] initWithWindow:window commandPath:argv[1]];
    [NSTimer scheduledTimerWithTimeInterval:0.05 target:controller selector:@selector(poll:)
            userInfo:nil repeats:YES];
    fprintf(stderr, "ORACLE ready title=PomletResizeOracle initial-content=681x480 commands=%s\n", argv[1]);
    fflush(stderr);
    [window orderFront:nil];
    [application run];

    [controller release];
    [window release];
    [pool drain];
    return 0;
}
