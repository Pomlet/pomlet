//! Embedding a GTK toplevel into a foreign X11 parent.
//!
//! The calls go through GTK's own Xlib connection: reparenting on another
//! connection races GTK's first map and leaves the surface at the root.
//! GTK 4.18 deprecates its X11 API, but embedding has no other route.
#![allow(deprecated)]

use std::sync::OnceLock;

use gdk4_x11::x11::xlib::{self, Xlib};
use gdk4_x11::{X11Display, X11Surface};
use gtk4::prelude::*;

fn xlib() -> &'static Xlib {
    static XLIB: OnceLock<Xlib> = OnceLock::new();
    // GTK's X11 backend already loaded libX11; this resolves the same library.
    XLIB.get_or_init(|| Xlib::open().expect("libX11 is loaded by the GTK X11 backend"))
}

/// The portal's "x11:XID" name of a realized window on the X11 backend.
pub fn window_handle(window: &gtk4::Window) -> Option<String> {
    let surface = window.surface()?.downcast::<X11Surface>().ok()?;
    Some(format!("x11:{:x}", surface.xid()))
}

/// A realized GTK toplevel's X11 window on GTK's display connection.
pub struct Embedded {
    display: X11Display,
    window: xlib::Window,
}

impl Embedded {
    /// Requires a realized window on the X11 backend.
    pub fn new(window: &gtk4::Window) -> Option<Self> {
        let display = WidgetExt::display(window).downcast::<X11Display>().ok()?;
        let surface = window.surface()?.downcast::<X11Surface>().ok()?;
        Some(Embedded { display, window: surface.xid() })
    }

    pub fn xid(&self) -> u32 {
        self.window as u32
    }

    /// Runs one request under an X error trap: the foreign parent may vanish.
    fn call(&self, request: impl FnOnce(&Xlib, *mut xlib::Display) -> i32) {
        self.display.error_trap_push();
        // SAFETY: the display pointer belongs to `self.display`, which this
        // value keeps alive; Xlib is only used from GTK's thread.
        request(xlib(), unsafe { self.display.xdisplay() });
        self.display.error_trap_pop_ignored();
    }

    /// Reparents before the first map so GTK maps the surface in place.
    pub fn reparent(&self, parent: u32) {
        self.call(|x, display| unsafe { (x.XReparentWindow)(display, self.window, parent.into(), 0, 0) });
    }

    /// GTK layouts may move the toplevel; keep it at the parent's origin.
    pub fn restore_origin(&self) {
        self.call(|x, display| unsafe { (x.XMoveWindow)(display, self.window, 0, 0) });
    }

    pub fn claim_focus(&self) {
        self.call(|x, display| unsafe {
            (x.XSetInputFocus)(display, self.window, xlib::RevertToParent, xlib::CurrentTime)
        });
    }

    /// Destroys the window even if the parent already vanished.
    pub fn destroy(self, window: gtk4::Window) {
        self.display.error_trap_push();
        window.destroy();
        self.call(|x, display| unsafe { (x.XSync)(display, xlib::False) });
        self.display.error_trap_pop_ignored();
    }
}
