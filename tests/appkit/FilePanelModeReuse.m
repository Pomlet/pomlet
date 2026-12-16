#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>
#include <dlfcn.h>
#include <X11/Xatom.h>
#include <X11/Xutil.h>

@interface NSWindow (ReuseWindow)
- (id)platformWindow;
- (NSView *)_backgroundView;
@end
@interface NSObject (ReuseNativeWindow)
- (unsigned long)windowHandle;
- (NSInteger)windowBorderType;
@end
@interface ReuseX11Display : NSObject
+ (instancetype)currentDisplay;
- (Display *)display;
@end

@interface ReuseAlertDriver : NSObject
@property(assign) NSAlert *alert;
@property BOOL clicked;
@property NSTimeInterval deadline;
@end
@implementation ReuseAlertDriver
- (void)tick:(NSTimer *)timer
{
    if (NSApp.modalWindow == _alert.window) {
        _clicked = YES;
        [timer invalidate];
        [_alert.buttons[0] performClick:nil];
    } else if ([NSDate timeIntervalSinceReferenceDate] > _deadline) {
        [timer invalidate];
        [NSApp abortModal];
    }
}
@end

static BOOL nativeModal(NSWindow *window)
{
    Display *display = [(ReuseX11Display *)[NSClassFromString(@"X11Display") currentDisplay] display];
    Atom (*intern)(Display *, const char *, Bool) = dlsym(RTLD_DEFAULT, "XInternAtom");
    int (*get)(Display *, Window, Atom, long, long, Bool, Atom, Atom *, int *,
        unsigned long *, unsigned long *, unsigned char **) = dlsym(RTLD_DEFAULT, "XGetWindowProperty");
    int (*freeData)(void *) = dlsym(RTLD_DEFAULT, "XFree");
    assert(display && intern && get && freeData);
    Atom type = None;
    int format = 0;
    unsigned long count = 0, remaining = 0;
    unsigned char *data = NULL;
    assert(get(display, [[window platformWindow] windowHandle], intern(display, "_NET_WM_STATE", False),
        0, 32, False, XA_ATOM, &type, &format, &count, &remaining, &data) == Success);
    BOOL actual = NO;
    for (unsigned long i = 0; i < count; ++i)
        actual |= ((unsigned long *)data)[i] == intern(display, "_NET_WM_STATE_MODAL", False);
    if (data) freeData(data);
    return actual;
}

// A mapped window asks the window manager to change _NET_WM_STATE (EWMH), which it does
// asynchronously, so the run loop runs until the property follows or the deadline passes.
static void checkNative(NSWindow *window, BOOL modal)
{
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:2];
    while (nativeModal(window) != modal && [deadline timeIntervalSinceNow] > 0)
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
            beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
    assert(nativeModal(window) == modal);
}

static NSWindow *window(void)
{
    NSWindow *result = [[NSWindow alloc] initWithContentRect:NSMakeRect(80, 90, 600, 500)
        styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable
        backing:NSBackingStoreBuffered defer:NO];
    [result setReleasedWhenClosed:NO];
    return result;
}

static void check(NSWindow *parent, BOOL open)
{
    NSSavePanel *panel = open ? [NSOpenPanel openPanel] : [NSSavePanel savePanel];
    [panel setReleasedWhenClosed:NO];
    [panel setFrameOrigin:NSMakePoint(33, 44)];
    NSWindowStyleMask style = panel.styleMask;
    NSInteger border = [(id)[panel _backgroundView] windowBorderType];
    NSInteger level = panel.level;
    NSRect original = panel.frame;
    __block NSUInteger callbacks = 0;
    for (NSUInteger iteration = 0; iteration < 3; ++iteration) {
        // Showing the panel modeless centers it; a sheet returns it to where it was before the sheet.
        original.origin = panel.frame.origin;
        [panel beginSheetModalForWindow:parent completionHandler:^(NSModalResponse response) {
            assert(response == NSModalResponseCancel && panel.sheetParent == nil);
            assert(panel.styleMask == style && panel.level == level);
            assert([(id)[panel _backgroundView] windowBorderType] == border);
            ++callbacks;
        }];
        assert(parent.attachedSheet == panel && panel.isSheet);
        if (iteration == 0) {
            NSRect resized = panel.frame;
            resized.size.width += 40;
            resized.size.height += 20;
            [panel setFrame:resized display:NO];
            original.size = resized.size;
        }
        [panel cancel:nil];
        assert(callbacks == iteration * 2 + 1 && !panel.visible && panel.isSheet);
        assert(panel.styleMask == style && NSEqualRects(panel.frame, original));
        checkNative(panel, NO);
        [panel beginWithCompletionHandler:^(NSModalResponse response) {
            assert(response == NSModalResponseCancel && NSApp.modalWindow == nil);
            ++callbacks;
        }];
        assert(panel.visible && panel.styleMask == style && panel.isSheet);
        checkNative(panel, NO);
        [panel close];
        assert(callbacks == (iteration + 1) * 2 && !panel.visible);
    }
    [panel close];
}

static void checkAlert(NSWindow *parent)
{
    NSAlert *alert = [[NSAlert alloc] init];
    [alert setMessageText:@"Owned sheet reuse"];
    [alert addButtonWithTitle:@"Continue"];
    __block NSUInteger callbacks = 0;
    [alert beginSheetModalForWindow:parent completionHandler:^(NSModalResponse response) {
        assert(response == NSAlertFirstButtonReturn);
        ++callbacks;
    }];
    [alert.buttons[0] performClick:nil];
    assert(callbacks == 1 && parent.attachedSheet == nil && alert.window.isSheet);

    ReuseAlertDriver *driver = [[ReuseAlertDriver alloc] init];
    driver.alert = alert;
    driver.deadline = [NSDate timeIntervalSinceReferenceDate] + 4;
    NSTimer *timer = [NSTimer timerWithTimeInterval:0.01 target:driver
        selector:@selector(tick:) userInfo:nil repeats:YES];
    [[NSRunLoop currentRunLoop] addTimer:timer forMode:NSModalPanelRunLoopMode];
    assert([alert runModal] == NSAlertFirstButtonReturn);
    [timer invalidate];
    assert(driver.clicked && NSApp.modalWindow == nil && callbacks == 1);
    [driver release];
    [alert release];
}

int main(void)
{
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *parent = window();
        [parent makeKeyAndOrderFront:nil];
        check(parent, NO);
        check(parent, YES);
        checkAlert(parent);
        [parent close]; [parent release];
        puts("FILE PANEL MODE REUSE PASS sheet-modeless-cycles+style+border+origin+resize+native-state+history");
    }
}
