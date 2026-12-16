#import <AppKit/AppKit.h>
#include <X11/Xatom.h>
#include <X11/Xutil.h>
#include <assert.h>
#include <dlfcn.h>
#include <stdio.h>
#include <string.h>

@interface NSWindow (OwnedWindowPolicy)
- (id)platformWindow;
@end

@interface NSObject (OwnedWindowPolicyBackend)
+ (id)currentDisplay;
- (unsigned long)windowHandle;
- (void)setModal:(BOOL)modal;
@end

@interface OwnedX11Display : NSObject
- (Display *)display;
@end

// Sheet history alone must not mark a later standalone panel as modal.
// A window that becomes a sheet after its platform window exists.
@interface LateSheetWindow : NSWindow {
@public
    BOOL _lateSheet;
}
@end
@implementation LateSheetWindow
// The backend asks whether the window is presented as a sheet now; -isSheet also covers sheet history.
- (BOOL)_isPresentedAsSheet { return _lateSheet; }
- (BOOL)isSheet { return _lateSheet; }
@end

@interface OwnedFormerSheetPanel : NSPanel
@end
@implementation OwnedFormerSheetPanel
- (BOOL)isSheet { return YES; }
@end

static void checkWindow(Class windowClass, NSUInteger style, BOOL overrideRedirect,
                        const char *windowType, unsigned index) {
    NSWindow *window = [[windowClass alloc] initWithContentRect:NSMakeRect(0, 0, 580, 672)
        styleMask:style backing:NSBackingStoreBuffered defer:NO];
    assert(window);
    [window setReleasedWhenClosed:NO];
    Display *display = [(OwnedX11Display *)[NSClassFromString(@"X11Display") currentDisplay] display];
    Window handle = [[window platformWindow] windowHandle];
    assert(display && handle);

    Status (*getAttributes)(Display *, Window, XWindowAttributes *) = dlsym(RTLD_DEFAULT, "XGetWindowAttributes");
    Atom (*internAtom)(Display *, const char *, Bool) = dlsym(RTLD_DEFAULT, "XInternAtom");
    int (*getProperty)(Display *, Window, Atom, long, long, Bool, Atom, Atom *, int *, unsigned long *, unsigned long *, unsigned char **) = dlsym(RTLD_DEFAULT, "XGetWindowProperty");
    int (*freeData)(void *) = dlsym(RTLD_DEFAULT, "XFree");
    assert(getAttributes && internAtom && getProperty && freeData);

    XWindowAttributes attributes;
    assert(getAttributes(display, handle, &attributes));
    printf("X11 WINDOW POLICY case=%u mapped=%d override=%d\n", index, attributes.map_state, attributes.override_redirect);
    fflush(stdout);
    assert(attributes.map_state == IsUnmapped);
    assert(attributes.override_redirect == overrideRedirect);

    Atom type = None;
    int format = 0;
    unsigned long count = 0, remaining = 0;
    unsigned char *data = NULL;
    Atom typeProperty = internAtom(display, "_NET_WM_WINDOW_TYPE", False);
    assert(getProperty(display, handle, typeProperty, 0, 1, False, XA_ATOM,
        &type, &format, &count, &remaining, &data) == Success);
    assert(type == XA_ATOM && format == 32 && count == 1 && remaining == 0 && data);
    assert(*(unsigned long *)data == internAtom(display, windowType, False));
    freeData(data);

    data = NULL;
    assert(getProperty(display, handle, internAtom(display, "_NET_WM_STATE", False),
        0, 8, False, XA_ATOM, &type, &format, &count, &remaining, &data) == Success);
    // Panels, menus and other windows macOS leaves out of its window list skip the task bar and pager
    // (upstream 304541020); an application window has no state before it is mapped.
    BOOL listed = [windowClass isSubclassOfClass:[NSWindow class]] && ![windowClass isSubclassOfClass:[NSPanel class]];
    // A sheet is modal (upstream 7d9c778c0).
    BOOL modal = [windowClass instancesRespondToSelector:@selector(isSheet)] &&
                 strcmp(windowType, "_NET_WM_WINDOW_TYPE_DIALOG") == 0;
    assert(remaining == 0 && (listed ? count == 0 : count <= 3));
    for (unsigned long state = 0; state < count; state++) {
        Atom atom = ((unsigned long *)data)[state];
        assert(atom == internAtom(display, "_NET_WM_STATE_SKIP_TASKBAR", False) ||
               atom == internAtom(display, "_NET_WM_STATE_SKIP_PAGER", False) ||
               (modal && atom == internAtom(display, "_NET_WM_STATE_MODAL", False)));
    }
    if (data)
        freeData(data);

    Atom motif = internAtom(display, "_MOTIF_WM_HINTS", False);
    data = NULL;
    assert(getProperty(display, handle, motif, 0, 5, False, motif,
        &type, &format, &count, &remaining, &data) == Success);
    if (style == NSBorderlessWindowMask) {
        assert(type == motif && format == 32 && count == 5 && remaining == 0 && data);
        const unsigned long *hints = (const unsigned long *)data;
        assert(hints[0] == 2 && hints[2] == 0);
    } else {
        assert(type == None && count == 0 && data == NULL);
    }
    if (data)
        freeData(data);

    // Inherited public window construction avoids menu tracking/private view setup.
    [window close];
    [window release];
}

static void checkProperty(Display *display, Window window, const char *name,
                          Atom expectedType, unsigned long expected) {
    Atom (*intern)(Display *, const char *, Bool) = dlsym(RTLD_DEFAULT, "XInternAtom");
    int (*get)(Display *, Window, Atom, long, long, Bool, Atom, Atom *, int *,
               unsigned long *, unsigned long *, unsigned char **) = dlsym(RTLD_DEFAULT, "XGetWindowProperty");
    int (*freeData)(void *) = dlsym(RTLD_DEFAULT, "XFree");
    assert(intern && get && freeData);
    Atom type = None;
    int format = 0;
    unsigned long count = 0, remaining = 0;
    unsigned char *data = NULL;
    assert(get(display, window, intern(display, name, False), 0, 8, False,
        expectedType, &type, &format, &count, &remaining, &data) == Success);
    assert(remaining == 0);
    if (expected == None) {
        assert(count == 0);
    } else {
        assert(type == expectedType && format == 32 && count == 1 && data);
        assert(*(unsigned long *)data == expected);
    }
    if (data)
        freeData(data);
}

static void checkLateModality(void) {
    NSWindow *parent = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 100, 40)
        styleMask:NSTitledWindowMask backing:NSBackingStoreBuffered defer:NO];
    [parent setReleasedWhenClosed:NO];
    [parent makeMainWindow];
    LateSheetWindow *dialog = [[LateSheetWindow alloc] initWithContentRect:NSMakeRect(0, 0, 100, 40)
        styleMask:NSTitledWindowMask backing:NSBackingStoreBuffered defer:NO];
    [dialog setReleasedWhenClosed:NO];
    id platform = [dialog platformWindow];
    assert([platform respondsToSelector:@selector(setModal:)]);
    Display *display = [(OwnedX11Display *)[NSClassFromString(@"X11Display") currentDisplay] display];
    Window handle = [platform windowHandle];
    Atom (*intern)(Display *, const char *, Bool) = dlsym(RTLD_DEFAULT, "XInternAtom");
    Status (*attributes)(Display *, Window, XWindowAttributes *) = dlsym(RTLD_DEFAULT, "XGetWindowAttributes");
    assert(intern && attributes);

    for (unsigned phase = 0; phase < 3; ++phase) {
        // The window manager hints follow the window's AppKit modality, which -setModal: announces;
        // the old fixture made a plain window modal by the call alone (Pomlet 27d677df9).
        if (phase) {
            dialog->_lateSheet = phase == 1;
            [platform setModal:phase == 1];
        }
        BOOL modal = phase == 1;
        checkProperty(display, handle, "_NET_WM_WINDOW_TYPE", XA_ATOM,
            intern(display, modal ? "_NET_WM_WINDOW_TYPE_DIALOG" : "_NET_WM_WINDOW_TYPE_NORMAL", False));
        // An unmapped window writes its _NET_WM_STATE when it is mapped (X11Window.m -ensureMapped), which
        // EWMH allows for a withdrawn window; until then the state names no modality.
        checkProperty(display, handle, "_NET_WM_STATE", XA_ATOM, None);
        checkProperty(display, handle, "WM_TRANSIENT_FOR", XA_WINDOW,
            modal ? [[parent platformWindow] windowHandle] : None);
        XWindowAttributes state;
        assert(attributes(display, handle, &state) && state.map_state == IsUnmapped);
        assert(!parent.visible && !dialog.visible);
    }
    [dialog close];
    [dialog release];
    [parent close];
    [parent release];
    puts("X11 WINDOW POLICY PASS late modality and transient-parent transitions");
}

int main(void) {
    @autoreleasepool {
        (void)[NSApplication sharedApplication];
        Class menu = NSClassFromString(@"NSMenuWindow");
        Class popup = NSClassFromString(@"NSPopUpWindow");
        assert(menu && popup && [menu isSubclassOfClass:[NSPanel class]] && [popup isSubclassOfClass:[NSPanel class]]);
        // A borderless window that cannot become key stays out of the window manager's hands
        // (X11Window.m); the old expectation of a managed one gave no reason.
        checkWindow([NSWindow class], NSBorderlessWindowMask, YES, "_NET_WM_WINDOW_TYPE_NORMAL", 0);
        checkWindow([NSPanel class], NSBorderlessWindowMask, NO, "_NET_WM_WINDOW_TYPE_UTILITY", 1);
        // -isSheet stays YES once a window has run as a sheet (documented); only a sheet presented now
        // is a modal dialog, so a former sheet is a plain panel. Menus are the EWMH dropdown and pop-up
        // menus (X11Window.m). The old MENU type gave no reason.
        checkWindow([OwnedFormerSheetPanel class], NSBorderlessWindowMask, NO, "_NET_WM_WINDOW_TYPE_UTILITY", 2);
        checkWindow(menu, NSBorderlessWindowMask, YES, "_NET_WM_WINDOW_TYPE_DROPDOWN_MENU", 3);
        checkWindow(popup, NSBorderlessWindowMask, YES, "_NET_WM_WINDOW_TYPE_POPUP_MENU", 4);
        checkWindow([NSWindow class], NSTitledWindowMask, NO, "_NET_WM_WINDOW_TYPE_NORMAL", 5);
        checkWindow(menu, NSTitledWindowMask, NO, "_NET_WM_WINDOW_TYPE_DROPDOWN_MENU", 6);
        checkLateModality();
    }
    puts("X11 WINDOW POLICY PASS hidden-normal-utility-dialog-menu-popup decoration styles");
    return 0;
}
