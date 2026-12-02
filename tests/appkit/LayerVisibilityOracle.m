#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#include <stdio.h>
#include <string.h>

@interface QuietWindow : NSWindow
@end
@implementation QuietWindow
- (BOOL)canBecomeKeyWindow { return NO; }
- (BOOL)canBecomeMainWindow { return NO; }
@end

@interface SolidView : NSView {
    BOOL _red;
}
- (id)initWithFrame:(NSRect)frame red:(BOOL)red;
@end
@implementation SolidView
- (id)initWithFrame:(NSRect)frame red:(BOOL)red
{
    self = [super initWithFrame:frame];
    if (self) _red = red;
    return self;
}
- (BOOL)isOpaque { return YES; }
- (void)drawRect:(NSRect)dirtyRect
{
    [[NSColor colorWithDeviceRed:_red ? 1 : 0 green:_red ? 0 : 1 blue:0 alpha:1] setFill];
    NSRectFill([self bounds]);
}
@end

@interface VisibilityController : NSObject {
    NSView *_root;
    NSView *_visibleParent;
    NSView *_hiddenParent;
    SolidView *_child;
    const char *_commands;
    long _offset;
    BOOL _manualHidden;
    unsigned _failures;
}
- (id)initWithRoot:(NSView *)root commands:(const char *)commands;
- (void)poll:(NSTimer *)timer;
@end

@implementation VisibilityController
- (SolidView *)newChildHidden:(BOOL)hidden
{
    SolidView *child = [[SolidView alloc] initWithFrame:NSMakeRect(0, 0, 300, 200) red:YES];
    [child setHidden:hidden];
    [child setWantsLayer:YES];
    return child;
}

- (void)report:(const char *)phase checkLayer:(BOOL)check
{
    CALayer *layer = [_child layer];
    BOOL effectiveHidden = [_child isHiddenOrHasHiddenAncestor];
    BOOL expected = effectiveHidden || _manualHidden;
    BOOL matched = layer != nil && [layer isHidden] == expected;
    if (check && !matched) ++_failures;

    NSRect frame = [_child frame];
    fprintf(stderr, "VIS phase=%s ownHidden=%d effectiveHidden=%d manualHidden=%d layerExists=%d layerHidden=%d windowAttached=%d parent=%s frame=%.0f,%.0f %.0fx%.0f expectedLayerHidden=%d assertion=%s failures=%u\n",
            phase, [_child isHidden], effectiveHidden, _manualHidden, layer != nil, [layer isHidden],
            [_child window] != nil, [_child superview] == _visibleParent ? "A" :
            ([_child superview] == _hiddenParent ? "B" : "none"),
            frame.origin.x, frame.origin.y, frame.size.width, frame.size.height,
            expected, !check ? "unasserted" : (matched ? "matched" : "FAILED"), _failures);
    fflush(stderr);
    [_root setNeedsDisplay:YES];
    [_child setNeedsDisplay:YES];
    [[_root window] displayIfNeeded];
}

- (id)initWithRoot:(NSView *)root commands:(const char *)commands
{
    self = [super init];
    if (self) {
        _root = [root retain];
        _commands = commands;
        _visibleParent = [[NSView alloc] initWithFrame:NSMakeRect(40, 40, 300, 200)];
        _hiddenParent = [[NSView alloc] initWithFrame:NSMakeRect(400, 40, 300, 200)];
        [_hiddenParent setHidden:YES];
        [_root addSubview:_visibleParent];
        [_root addSubview:_hiddenParent];

        _child = [self newChildHidden:NO];
        [_visibleParent addSubview:_child];
        [self report:"initial" checkLayer:YES];
    }
    return self;
}

- (void)poll:(NSTimer *)timer
{
    FILE *file = fopen(_commands, "r");
    if (!file) return;

    fseek(file, _offset, SEEK_SET);
    char command[64];
    while (fgets(command, sizeof(command), file)) {
        command[strcspn(command, "\r\n")] = 0;
        BOOL check = YES;
        if (strcmp(command, "own-hide") == 0) [_child setHidden:YES];
        else if (strcmp(command, "own-show") == 0) [_child setHidden:NO];
        else if (strcmp(command, "parent-hide") == 0) [_visibleParent setHidden:YES];
        else if (strcmp(command, "parent-show") == 0) [_visibleParent setHidden:NO];
        else if (strcmp(command, "prehidden") == 0) {
            [_child removeFromSuperview];
            [_child release];
            _child = [self newChildHidden:YES];
            _manualHidden = NO;
            [self report:"prehidden-before-attachment" checkLayer:YES];
            [_visibleParent addSubview:_child];
        } else if (strcmp(command, "reparent-hidden") == 0) {
            [_child removeFromSuperview];
            [_hiddenParent addSubview:_child];
        } else if (strcmp(command, "reparent-visible") == 0) {
            [_child removeFromSuperview];
            [_visibleParent addSubview:_child];
        } else if (strcmp(command, "detach") == 0) {
            [_child removeFromSuperview];
            check = NO;
        } else if (strcmp(command, "attach") == 0) [_visibleParent addSubview:_child];
        else if (strcmp(command, "manual-layer-hide") == 0) {
            _manualHidden = YES;
            [[_child layer] setHidden:YES];
        } else if (strcmp(command, "manual-layer-show") == 0) {
            _manualHidden = NO;
            [[_child layer] setHidden:NO];
        } else if (strcmp(command, "quit") == 0) {
            fprintf(stderr, "VIS exiting failures=%u (capture and native mapping validation are external)\n", _failures);
            fflush(stderr);
            [NSApp terminate:nil];
        } else {
            fprintf(stderr, "VIS unknown-command=%s\n", command);
            check = NO;
        }
        [self report:command checkLayer:check];
    }
    _offset = ftell(file);
    fclose(file);
}

- (void)dealloc
{
    [_child release];
    [_visibleParent release];
    [_hiddenParent release];
    [_root release];
    [super dealloc];
}
@end

int main(int argc, const char **argv)
{
    if (argc != 2) {
        fprintf(stderr, "usage: LayerVisibilityOracle COMMAND_FILE\n");
        return 2;
    }

    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    NSApplication *app = [NSApplication sharedApplication];
    NSWindow *window = [[QuietWindow alloc] initWithContentRect:NSMakeRect(80, 80, 740, 300)
            styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    [window setTitle:@"PomletLayerVisibilityOracle"];
    [window setReleasedWhenClosed:NO];
    SolidView *root = [[SolidView alloc] initWithFrame:NSMakeRect(0, 0, 740, 300) red:NO];
    [window setContentView:root];
    [window orderFront:nil];
    VisibilityController *controller = [[VisibilityController alloc] initWithRoot:root commands:argv[1]];
    [NSTimer scheduledTimerWithTimeInterval:0.05 target:controller selector:@selector(poll:)
            userInfo:nil repeats:YES];

    [app run];

    [controller release];
    [root release];
    [window release];
    [pool drain];
    return 0;
}
