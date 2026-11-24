#import <AppKit/AppKit.h>
#include <X11/Xlib.h>
#include <X11/keysym.h>
#include <assert.h>
#include <dlfcn.h>
#include <stdio.h>

@interface NSWindow (NativeInputWindow)
- (id)platformWindow;
@end
@interface NSObject (NativeInputBackend)
+ (id)currentDisplay;
- (unsigned long)windowHandle;
@end
@interface NativeInputDisplay : NSObject
- (Display *)display;
@end

@interface NativeInputClient : NSView <NSTextInputClient>
@property(readonly) NSMutableString *text;
@end
@implementation NativeInputClient
- (instancetype)initWithFrame:(NSRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
        _text = [[NSMutableString alloc] init];
    return self;
}
- (void)dealloc { [_text release]; [super dealloc]; }
- (BOOL)acceptsFirstResponder { return YES; }
- (void)keyDown:(NSEvent *)event
{
    NSTextInputContext *context = self.inputContext;
    assert(context.client == self);
    assert([context handleEvent:event]);
}
- (void)insertText:(id)value replacementRange:(NSRange)range
{
    assert(range.location == NSNotFound);
    [_text appendString:[value isKindOfClass:[NSAttributedString class]] ? [value string] : value];
}
- (void)doCommandBySelector:(SEL)selector { assert(!"Unexpected command"); }
- (void)setMarkedText:(id)value selectedRange:(NSRange)selection replacementRange:(NSRange)range
{
    assert(!"Unexpected marked text");
}
- (void)unmarkText {}
- (NSRange)selectedRange { return NSMakeRange(_text.length, 0); }
- (NSRange)markedRange { return NSMakeRange(NSNotFound, 0); }
- (BOOL)hasMarkedText { return NO; }
- (NSArray *)validAttributesForMarkedText { return @[]; }
- (NSAttributedString *)attributedSubstringForProposedRange:(NSRange)range actualRange:(NSRangePointer)actual
{
    if (actual != NULL)
        *actual = NSMakeRange(NSNotFound, 0);
    return nil;
}
- (NSRect)firstRectForCharacterRange:(NSRange)range actualRange:(NSRangePointer)actual
{
    if (actual != NULL)
        *actual = range;
    return NSZeroRect;
}
- (NSUInteger)characterIndexForPoint:(NSPoint)point { return NSNotFound; }
@end

static void pumpUntil(BOOL (^done)(void))
{
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:3];
    while (!done() && [deadline timeIntervalSinceNow] > 0) {
        NSEvent *event = [NSApp nextEventMatchingMask:NSEventMaskAny
            untilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]
            inMode:NSDefaultRunLoopMode dequeue:YES];
        if (event != nil)
            [NSApp sendEvent:event];
    }
    assert(done());
}

static void sendKey(Display *display, Window target, KeySym symbol)
{
    KeyCode (*keycode)(Display *, KeySym) = dlsym(RTLD_DEFAULT, "XKeysymToKeycode");
    Status (*send)(Display *, Window, Bool, long, XEvent *) = dlsym(RTLD_DEFAULT, "XSendEvent");
    int (*sync)(Display *, Bool) = dlsym(RTLD_DEFAULT, "XSync");
    assert(keycode && send && sync);
    XEvent event = {0};
    event.xkey.display = display;
    event.xkey.window = target;
    event.xkey.root = DefaultRootWindow(display);
    event.xkey.same_screen = True;
    event.xkey.keycode = keycode(display, symbol);
    assert(event.xkey.keycode != 0);
    event.type = KeyPress;
    assert(send(display, target, False, KeyPressMask, &event));
    event.type = KeyRelease;
    assert(send(display, target, False, KeyReleaseMask, &event));
    sync(display, False);
}

int main(void)
{
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 360, 180)
            styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
        [window setReleasedWhenClosed:NO];
        NSTextView *editor = [[NSTextView alloc] initWithFrame:NSMakeRect(10, 10, 340, 160)];
        [window.contentView addSubview:editor];
        [window makeKeyAndOrderFront:nil];
        assert([window makeFirstResponder:editor]);
        Display *display = [(NativeInputDisplay *)[NSClassFromString(@"X11Display") currentDisplay] display];
        Window handle = [[window platformWindow] windowHandle];
        int (*focus)(Display *, Window, int, Time) = dlsym(RTLD_DEFAULT, "XSetInputFocus");
        int (*sync)(Display *, Bool) = dlsym(RTLD_DEFAULT, "XSync");
        Window (*create)(Display *, Window, int, int, unsigned, unsigned, unsigned, unsigned long, unsigned long) =
            dlsym(RTLD_DEFAULT, "XCreateSimpleWindow");
        int (*map)(Display *, Window) = dlsym(RTLD_DEFAULT, "XMapWindow");
        int (*destroy)(Display *, Window) = dlsym(RTLD_DEFAULT, "XDestroyWindow");
        assert(display && handle && focus && sync && create && map && destroy);
        focus(display, handle, RevertToPointerRoot, CurrentTime);
        sync(display, False);
        pumpUntil(^BOOL { return NSApp.active; });
        assert(NSApp.keyWindow == window && window.firstResponder == editor);
        sendKey(display, handle, XK_a);
        pumpUntil(^BOOL { return [editor.string isEqualToString:@"a"]; });

        __block NSUInteger activated = 0, deactivated = 0;
        NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
        id activeObserver = [center addObserverForName:NSApplicationDidBecomeActiveNotification
            object:NSApp queue:nil usingBlock:^(NSNotification *notification) {
                assert(NSApp.active);
                ++activated;
            }];
        id inactiveObserver = [center addObserverForName:NSApplicationDidResignActiveNotification
            object:NSApp queue:nil usingBlock:^(NSNotification *notification) {
                assert(!NSApp.active);
                ++deactivated;
            }];
        Window other = create(display, DefaultRootWindow(display), 400, 0, 100, 80, 0, 0, 0);
        assert(other != None);
        map(display, other);
        for (NSUInteger cycle = 0; cycle < 3; ++cycle) {
            focus(display, other, RevertToPointerRoot, CurrentTime);
            sync(display, False);
            pumpUntil(^BOOL { return !NSApp.active; });
            assert(deactivated == cycle + 1);
            focus(display, handle, RevertToPointerRoot, CurrentTime);
            sync(display, False);
            pumpUntil(^BOOL { return NSApp.active; });
            assert(activated == cycle + 1 && NSApp.keyWindow == window);
            assert(window.firstResponder == editor);
            sendKey(display, handle, XK_b);
            NSUInteger expected = cycle + 2;
            pumpUntil(^BOOL { return editor.string.length == expected; });
        }
        assert([editor.string isEqualToString:@"abbb"]);
        [center removeObserver:activeObserver];
        [center removeObserver:inactiveObserver];

        NativeInputClient *client = [[NativeInputClient alloc] initWithFrame:editor.frame];
        [window.contentView addSubview:client];
        assert([window makeFirstResponder:client]);
        sendKey(display, handle, XK_x);
        pumpUntil(^BOOL { return [client.text isEqualToString:@"x"]; });
        assert(window.firstResponder == client);
        focus(display, other, RevertToPointerRoot, CurrentTime);
        sync(display, False);
        pumpUntil(^BOOL { return !NSApp.active; });
        focus(display, handle, RevertToPointerRoot, CurrentTime);
        sync(display, False);
        pumpUntil(^BOOL { return NSApp.active; });
        sendKey(display, handle, XK_y);
        pumpUntil(^BOOL { return [client.text isEqualToString:@"xy"]; });
        assert(window.firstResponder == client);
        destroy(display, other);
        [window close];
        [client release];
        [editor release];
        [window release];
        puts("NATIVE WINDOW INPUT PASS X11-focus+activation+notifications+keyboard+text-view+input-client+refocus");
    }
}
