//! Own windows shared by the views of one client window.
//!
//! A Wayland client cannot embed the helper's surfaces, so a view without an embedding parent
//! gets a window of its own. Views that sit in the same client window (named by the client's
//! xdg-foreign handle of it) share one: on macOS they are layers of that window, so hiding one
//! reveals the one below it instead of closing a window and opening another.

use std::cell::{Cell, RefCell};
use std::collections::HashMap;
use std::rc::{Rc, Weak};

use glib::SignalHandlerId;
use gtk4::prelude::*;
use webkit6::WebView;
use webkit6::prelude::*;

/// The shared windows by the handle of their client window.
#[derive(Default)]
pub struct Groups(RefCell<HashMap<String, Weak<Group>>>);

impl Groups {
    pub fn join(&self, handle: &str) -> Rc<Group> {
        let mut groups = self.0.borrow_mut();
        groups.retain(|_, group| group.strong_count() > 0);
        if let Some(group) = groups.get(handle).and_then(Weak::upgrade) {
            return group;
        }
        let group = Group::new(handle);
        groups.insert(handle.to_owned(), Rc::downgrade(&group));
        group
    }
}

struct Member {
    web: WebView,
    /// The client asked for the view's window to be shown.
    visible: Cell<bool>,
    /// The client has not hidden the view itself.
    content_visible: Cell<bool>,
    title: SignalHandlerId,
    /// Receives the xdg-foreign handle the portal places dialogs over.
    parent: Box<dyn Fn(&str)>,
}

pub struct Group {
    handle: String,
    window: gtk4::Window,
    layers: gtk4::Overlay,
    members: RefCell<Vec<Member>>,
    exported: RefCell<Option<String>>,
}

impl Group {
    fn new(handle: &str) -> Rc<Group> {
        let layers = gtk4::Overlay::new();
        layers.set_child(Some(&gtk4::Box::new(gtk4::Orientation::Vertical, 0)));
        let window = gtk4::Window::builder().child(&layers).resizable(false).deletable(false).build();
        // The client closes its views; the window manager cannot.
        window.connect_close_request(|_| glib::Propagation::Stop);
        WidgetExt::realize(&window);
        if let Some(toplevel) = wayland_toplevel(&window) {
            toplevel.set_transient_for_exported(handle);
        }

        let group = Rc::new(Group {
            handle: handle.to_owned(),
            window,
            layers,
            members: RefCell::default(),
            exported: RefCell::default(),
        });
        let weak = Rc::downgrade(&group);
        group.window.connect_map(move |_| {
            if let Some(group) = weak.upgrade() {
                group.export_handle();
            }
        });
        let weak = Rc::downgrade(&group);
        group.window.connect_unmap(move |_| {
            if let Some(group) = weak.upgrade() {
                group.drop_handle();
            }
        });
        group
    }

    pub fn handle(&self) -> &str {
        &self.handle
    }

    /// Adds the view's page as the top layer. It stays hidden until the client shows its window.
    pub fn add(self: &Rc<Self>, web: &WebView, parent: Box<dyn Fn(&str)>) {
        self.layers.add_overlay(web);
        self.layers.set_measure_overlay(web, true);
        let weak = Rc::downgrade(self);
        let title = web.connect_title_notify(move |_| {
            if let Some(group) = weak.upgrade() {
                group.update();
            }
        });
        if let Some(handle) = self.exported.borrow().as_deref() {
            parent(handle);
        }
        self.members.borrow_mut().push(Member { web: web.clone(), visible: Cell::new(false), content_visible: Cell::new(true), title, parent });
        self.update();
    }

    pub fn remove(&self, web: &WebView) {
        let removed = {
            let mut members = self.members.borrow_mut();
            let index = members.iter().position(|member| &member.web == web);
            index.map(|index| members.remove(index))
        };
        if let Some(member) = removed {
            member.web.disconnect(member.title);
            (member.parent)("");
            self.layers.remove_overlay(web);
            self.update();
        }
    }

    pub fn set_visible(&self, web: &WebView, visible: bool) {
        if let Some(member) = self.members.borrow().iter().find(|member| &member.web == web) {
            member.visible.set(visible);
        }
        self.update();
    }

    /// A hidden page keeps its place, so the window keeps its size while the client hides all of
    /// them, as a sheet does; it only stops drawing and taking input, revealing the pages below.
    pub fn set_content_visible(&self, web: &WebView, visible: bool) {
        if let Some(member) = self.members.borrow().iter().find(|member| &member.web == web) {
            member.content_visible.set(visible);
        }
        web.set_opacity(if visible { 1.0 } else { 0.0 });
        web.set_can_target(visible);
        self.update();
    }

    /// The window is mapped while the client shows any of its views, and is titled by the topmost
    /// page that is not hidden.
    pub fn update(&self) {
        let members = self.members.borrow();
        let title = members.iter().rev().find(|member| member.content_visible.get()).and_then(|member| member.web.title());
        if let Some(title) = title {
            self.window.set_title(Some(&title));
        }
        let visible = members.iter().any(|member| member.visible.get());
        drop(members);
        if visible && !self.window.is_visible() {
            self.window.present();
        } else if !visible && self.window.is_visible() {
            self.window.set_visible(false);
        }
    }

    /// The portal places its dialogs over the window by its xdg-foreign handle, which lasts as
    /// long as the window is mapped.
    fn export_handle(self: &Rc<Self>) {
        let Some(toplevel) = wayland_toplevel(&self.window) else { return };
        let weak = Rc::downgrade(self);
        toplevel.export_handle(move |_, handle| {
            let (Some(group), Ok(handle)) = (weak.upgrade(), handle) else { return };
            if group.window.is_mapped() {
                for member in group.members.borrow().iter() {
                    (member.parent)(&format!("wayland:{handle}"));
                }
                group.exported.replace(Some(format!("wayland:{handle}")));
            }
        });
    }

    fn drop_handle(&self) {
        let Some(handle) = self.exported.take() else { return };
        if let (Some(toplevel), Some(handle)) = (wayland_toplevel(&self.window), handle.strip_prefix("wayland:")) {
            toplevel.drop_exported_handle(handle);
        }
        for member in self.members.borrow().iter() {
            (member.parent)("");
        }
    }
}

impl Drop for Group {
    fn drop(&mut self) {
        self.window.destroy();
    }
}

pub fn wayland_toplevel(window: &gtk4::Window) -> Option<gdk4_wayland::WaylandToplevel> {
    window.surface()?.downcast().ok()
}
