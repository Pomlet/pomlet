#import <AppKit/AppKit.h>
#import <dispatch/dispatch.h>
#include <assert.h>
#include <stdio.h>
#include <dlfcn.h>
#include <X11/Xatom.h>
#include <X11/Xutil.h>

@interface NSObject (ModelessNativeWindow)
- (id)platformWindow;
- (unsigned long)windowHandle;
@end

@interface ModelessX11Display : NSObject
+ (instancetype)currentDisplay;
- (Display *)display;
@end

static NSUInteger destroyedTokens;
@interface ModelessToken : NSObject
@end
@implementation ModelessToken
- (void)dealloc { ++destroyedTokens; [super dealloc]; }
@end

@interface ModelessInputView : NSView
@property NSUInteger keys;
@end
@implementation ModelessInputView
- (BOOL)acceptsFirstResponder { return YES; }
- (void)keyDown:(NSEvent *)event { ++_keys; }
@end

static void checkNative(NSWindow *window)
{
    Display *display = [(ModelessX11Display *)[NSClassFromString(@"X11Display") currentDisplay] display];
    Atom (*intern)(Display *, const char *, Bool) = dlsym(RTLD_DEFAULT, "XInternAtom");
    int (*get)(Display *, Window, Atom, long, long, Bool, Atom, Atom *, int *,
        unsigned long *, unsigned long *, unsigned char **) = dlsym(RTLD_DEFAULT, "XGetWindowProperty");
    int (*freeData)(void *) = dlsym(RTLD_DEFAULT, "XFree");
    assert(display && intern && get && freeData);
    Atom type = None;
    int format = 0;
    unsigned long count = 0, remaining = 0;
    unsigned char *data = NULL;
    Window handle = [[window platformWindow] windowHandle];
    assert(get(display, handle, intern(display, "_NET_WM_STATE", False), 0, 32, False,
        XA_ATOM, &type, &format, &count, &remaining, &data) == Success);
    Atom modal = intern(display, "_NET_WM_STATE_MODAL", False);
    for (unsigned long index = 0; index < count; ++index)
        assert(((unsigned long *)data)[index] != modal);
    if (data) freeData(data);
    data = NULL;
    assert(get(display, handle, intern(display, "_NET_WM_WINDOW_TYPE", False), 0, 1, False,
        XA_ATOM, &type, &format, &count, &remaining, &data) == Success);
    assert(type == XA_ATOM && format == 32 && count == 1 && data != NULL);
    assert(*(unsigned long *)data == intern(display, "_NET_WM_WINDOW_TYPE_DIALOG", False));
    freeData(data);
}

@interface ModelessCloseObserver : NSObject
@property NSUInteger calls;
- (void)closing:(NSNotification *)notification;
@end
@implementation ModelessCloseObserver
- (void)closing:(NSNotification *)notification { ++_calls; [notification.object close]; }
@end

static NSOutlineView *findOutline(NSView *view)
{
    if ([view isKindOfClass:[NSOutlineView class]]) return (NSOutlineView *)view;
    for (NSView *child in view.subviews) {
        NSOutlineView *found = findOutline(child);
        if (found != nil) return found;
    }
    return nil;
}

static NSTextField *nameField(NSView *view)
{
    if ([view isKindOfClass:[NSTextField class]] && [(NSTextField *)view isEditable])
        return (NSTextField *)view;
    for (NSView *child in view.subviews) {
        NSTextField *found = nameField(child);
        if (found != nil) return found;
    }
    return nil;
}

@interface ModelessDriver : NSObject
@property(retain) NSSavePanel *panel;
@property(retain) NSWindow *other;
@property(retain) NSWindow *outer;
@property NSUInteger action;
@property BOOL sent;
@property BOOL timedOut;
@property double deadline;
- (void)tick:(NSTimer *)timer;
@end
@implementation ModelessDriver
- (void)tick:(NSTimer *)timer
{
    if ([NSDate timeIntervalSinceReferenceDate] > _deadline) {
        _timedOut = YES;
        [NSApp abortModal];
        [_panel close];
        [timer invalidate];
    } else if (!_sent && _panel.visible) {
        _sent = YES;
        assert(NSApp.modalWindow == _outer);
        assert(_panel.sheetParent == nil);
        checkNative(_panel);
        if (_outer == nil) {
            NSEvent *event = [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint
                modifierFlags:0 timestamp:0 windowNumber:_other.windowNumber context:nil
                characters:@"x" charactersIgnoringModifiers:@"x" isARepeat:NO keyCode:7];
            [NSApp sendEvent:event];
            assert([(ModelessInputView *)_other.contentView keys] == 1);
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (self.action == 0) {
                NSTextField *field = nameField(self.panel.contentView);
                assert(field != nil && [self.panel makeFirstResponder:field]);
                [(id)field.currentEditor insertText:@"modeless-entry"];
                [self.panel ok:nil];
            } else if (self.action == 1) {
                [self.panel cancel:nil];
            } else if (self.action == 3) {
                NSOutlineView *tree = findOutline(self.panel.contentView);
                assert(tree != nil && tree.numberOfRows == 1);
                [tree selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
                [self.panel ok:nil];
            } else if (self.action == 4) {
                NSTextField *field = nameField(self.panel.contentView);
                assert(field != nil && [self.panel makeFirstResponder:field]);
                NSEvent *escape = [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint
                    modifierFlags:0 timestamp:0 windowNumber:self.panel.windowNumber context:nil
                    characters:@"\033" charactersIgnoringModifiers:@"\033" isARepeat:NO keyCode:53];
                [NSApp sendEvent:escape];
            } else {
                [self.panel close];
            }
        });
    }
}
- (void)dealloc { [_panel release]; [_other release]; [_outer release]; [super dealloc]; }
@end

static void check(NSUInteger action, BOOL open, NSWindow *outer)
{
    ModelessDriver *driver = [[ModelessDriver alloc] init];
    driver.panel = open ? [NSOpenPanel openPanel] : [NSSavePanel savePanel];
    [driver.panel setReleasedWhenClosed:NO];
    [driver.panel setWorksWhenModal:YES];
    driver.panel.allowedFileTypes = @[@"txt"];
    driver.panel.nameFieldStringValue = @"suggested.txt";
    NSString *root = [NSTemporaryDirectory() stringByAppendingPathComponent:
        [[NSProcessInfo processInfo] globallyUniqueString]];
    NSFileManager *manager = [NSFileManager defaultManager];
    assert([manager createDirectoryAtPath:root withIntermediateDirectories:NO attributes:nil error:NULL]);
    driver.panel.directoryURL = [NSURL fileURLWithPath:root isDirectory:YES];
    if (action == 3)
        assert([[@"Existing modeless file\n" dataUsingEncoding:NSUTF8StringEncoding]
            writeToFile:[root stringByAppendingPathComponent:@"existing.txt"] atomically:YES]);
    driver.action = action;
    driver.outer = outer;
    driver.other = [[[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 200, 100)
        styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO] autorelease];
    [driver.other setReleasedWhenClosed:NO];
    ModelessInputView *input = [[ModelessInputView alloc] initWithFrame:driver.other.contentView.bounds];
    driver.other.contentView = input;
    [input release];
    [driver.other makeKeyAndOrderFront:nil];
    assert([driver.other makeFirstResponder:input]);
    driver.deadline = [NSDate timeIntervalSinceReferenceDate] + 4;
    __block NSUInteger callbacks = 0;
    __block BOOL returned = NO;
    NSUInteger priorDeaths = destroyedTokens;
    @autoreleasepool {
        ModelessToken *token = [[[ModelessToken alloc] init] autorelease];
        [driver.panel beginWithCompletionHandler:^(NSModalResponse response) {
            assert(returned && [NSThread isMainThread]);
            assert([token isKindOfClass:[ModelessToken class]]);
            assert(NSApp.modalWindow == outer && !driver.panel.visible);
            assert(response == ((action == 0 || action == 3) ? NSModalResponseOK : NSModalResponseCancel));
            if (action == 0) {
                assert([driver.panel.URL.lastPathComponent isEqualToString:@"modeless-entry.txt"]);
                NSData *payload = [@"Modeless round trip\n" dataUsingEncoding:NSUTF8StringEncoding];
                assert([payload writeToURL:driver.panel.URL options:NSDataWritingAtomic error:NULL]);
                assert([[NSData dataWithContentsOfURL:driver.panel.URL] isEqualToData:payload]);
            } else if (action == 3) {
                assert([driver.panel.URL.lastPathComponent isEqualToString:@"existing.txt"]);
                assert([[NSData dataWithContentsOfURL:driver.panel.URL]
                    isEqualToData:[@"Existing modeless file\n" dataUsingEncoding:NSUTF8StringEncoding]]);
            } else {
                assert(driver.panel.URL == nil);
            }
            ++callbacks;
        }];
        returned = YES;
        assert(callbacks == 0);
    }
    assert(destroyedTokens == priorDeaths);
    NSTimer *timer = [NSTimer timerWithTimeInterval:0.01 target:driver
        selector:@selector(tick:) userInfo:nil repeats:YES];
    [[NSRunLoop currentRunLoop] addTimer:timer forMode:NSDefaultRunLoopMode];
    [[NSRunLoop currentRunLoop] addTimer:timer forMode:NSModalPanelRunLoopMode];
    while (callbacks == 0 && [NSDate timeIntervalSinceReferenceDate] < driver.deadline + 1)
        [[NSRunLoop currentRunLoop] runMode:outer ? NSModalPanelRunLoopMode : NSDefaultRunLoopMode
            beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
    [timer invalidate];
    assert(!driver.timedOut && driver.sent && callbacks == 1);
    [driver.panel cancel:nil];
    assert(callbacks == 1 && NSApp.modalWindow == outer);
    assert(destroyedTokens == priorDeaths + 1);
    [driver.other close];
    [driver release];
    assert([manager removeItemAtPath:root error:NULL]);
}

int main(void)
{
    @autoreleasepool {
        [NSApplication sharedApplication];
        check(0, NO, nil);
        check(1, NO, nil);
        check(2, NO, nil);
        check(4, NO, nil);
        check(3, YES, nil);
        check(1, YES, nil);
        check(2, YES, nil);
        NSWindow *outer = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 200, 100)
            styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
        [outer setReleasedWhenClosed:NO];
        NSModalSession session = [NSApp beginModalSessionForWindow:outer];
        check(1, NO, outer);
        assert(NSApp.modalWindow == outer);
        [NSApp stopModal];
        [NSApp endModalSession:session];
        [outer close]; [outer release];
        NSSavePanel *panel = [NSSavePanel savePanel];
        [panel setReleasedWhenClosed:NO];
        __block NSUInteger calls = 0;
        [panel beginWithCompletionHandler:^(NSModalResponse response) {
            ++calls;
            [panel beginWithCompletionHandler:^(NSModalResponse second) { ++calls; }];
            [panel cancel:nil];
        }];
        [panel cancel:nil];
        assert(calls == 2 && !panel.visible);
        [panel beginWithCompletionHandler:nil];
        ModelessCloseObserver *observer = [[ModelessCloseObserver alloc] init];
        [[NSNotificationCenter defaultCenter] addObserver:observer selector:@selector(closing:)
            name:NSWindowWillCloseNotification object:panel];
        [panel close];
        assert(!panel.visible && observer.calls == 1);
        [[NSNotificationCenter defaultCenter] removeObserver:observer];
        [observer release];

        NSString *root = [NSTemporaryDirectory() stringByAppendingPathComponent:
            [[NSProcessInfo processInfo] globallyUniqueString]];
        NSFileManager *manager = [NSFileManager defaultManager];
        assert([manager createDirectoryAtPath:root withIntermediateDirectories:NO attributes:nil error:NULL]);
        panel.directoryURL = [NSURL fileURLWithPath:root isDirectory:YES];
        panel.nameFieldStringValue = @"reuse.txt";
        [panel beginWithCompletionHandler:^(NSModalResponse response) {
            assert(response == NSModalResponseOK);
            ++calls;
        }];
        [panel ok:nil];
        assert(calls == 3 && !panel.visible);
        [panel beginWithCompletionHandler:^(NSModalResponse response) { ++calls; }];
        NSTextField *field = nameField(panel.contentView);
        assert(field.currentEditor != nil && panel.firstResponder == field.currentEditor);
        assert([(NSTextView *)field.currentEditor selectedRange].length == field.stringValue.length);
        [panel cancel:nil];
        assert(calls == 4);
        assert([manager removeItemAtPath:root error:NULL]);

        NSSavePanel *second = [NSSavePanel savePanel];
        [second setReleasedWhenClosed:NO];
        [panel beginWithCompletionHandler:^(NSModalResponse response) { ++calls; }];
        [second beginWithCompletionHandler:^(NSModalResponse response) { ++calls; }];
        [panel cancel:nil];
        assert(calls == 5 && second.visible && NSApp.modalWindow == nil);
        [second cancel:nil];
        assert(calls == 6 && !second.visible);
        puts("MODELESS FILE PANEL PASS no-modal-stack+native-state+other-window+save-reopen+cancel+escape+close+ownership+reentrant+reuse+concurrent");
    }
}
