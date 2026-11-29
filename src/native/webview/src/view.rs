//! One embedded WebKit view and its protocol events.
//! Events carry numbers and engine-provided strings only; nothing is logged.

use std::cell::{Cell, RefCell};
use std::collections::HashMap;
use std::rc::Rc;
use std::time::Duration;

use glib::clone;
use glib::translate::IntoGlib;
use gtk4::prelude::*;
use webkit6::prelude::*;
use webkit6::{
    LoadEvent, NavigationPolicyDecision, NavigationType, PolicyDecision, PolicyDecisionType,
    ResponsePolicyDecision, URIRequest, UserContentInjectedFrames, UserContentManager, UserScript,
    UserScriptInjectionTime, WebContext, WebResource, WebView,
};

use crate::connection::Outbox;
use crate::diagnostics::{Diag, Diagnostics};
use crate::group::{self, Group, Groups};
use crate::passkeys::Passkeys;
use crate::probe;
use crate::protocol::{
    Create, Decision, ErrorKind, Event, NAVIGATION_OTHER, RESPONSE_MAIN, RESPONSE_MIME_SUPPORTED, UNKNOWN_LENGTH,
};
use crate::store::Store;
use crate::x11::{self, Embedded};

const POLICY_TIMEOUT: Duration = Duration::from_secs(30);
const SCRIPT_HANDLER: &str = "orielScript";

#[derive(Debug, thiserror::Error)]
#[error("the GTK window is not an X11 surface")]
pub struct NotX11;

struct Pending {
    decision: PolicyDecision,
    timeout: glib::SourceId,
}

pub struct View {
    window: gtk4::Window,
    web: WebView,
    /// The view has a window of its own instead of an embedding parent.
    own_window: bool,
    embedded: RefCell<Option<Embedded>>,
    /// xdg-foreign handle of the own window while it is mapped on Wayland.
    exported: RefCell<Option<String>>,
    /// The window this own-window view shares with the other views of its client window.
    group: RefCell<Option<Rc<Group>>>,
    /// The client shows the view's window.
    visible: Cell<bool>,
    /// The client has not hidden the view itself.
    content_visible: Cell<bool>,
    store: Rc<Store>,
    outbox: Outbox,
    diagnostics: Diagnostics,
    passkeys: Passkeys,
    policies: RefCell<HashMap<u32, Pending>>,
    last_policy: Cell<u32>,
    navigation: Cell<u32>,
}

impl View {
    pub fn create(
        context: &WebContext,
        store: Rc<Store>,
        request: &Create,
        outbox: Outbox,
        diagnostics: Diagnostics,
    ) -> Result<Rc<View>, NotX11> {
        let content = UserContentManager::new();
        let web = WebView::builder()
            .web_context(context)
            .network_session(&store.session)
            .user_content_manager(&content)
            .build();
        let (width, height) = (size(request.width), size(request.height));
        let own_window = request.parent == 0;
        let window = gtk4::Window::builder().child(&web).build();
        if own_window {
            // A Wayland client cannot embed another client's surface, so the page gets a
            // dialog-like window, sized by the client, titled by the page and shown on request.
            window.set_resizable(false);
            window.set_deletable(false);
            web.set_size_request(width, height);
            web.bind_property("title", &window, "title").sync_create().build();
            // The client closes the view; the window manager cannot.
            window.connect_close_request(|_| glib::Propagation::Stop);
        } else {
            window.set_decorated(false);
            window.set_default_size(width, height);
        }
        WidgetExt::realize(&window);

        // The portal's dialogs go over the embedding parent or the own window. A Wayland own
        // window only gets a handle once mapped.
        let (embedded, parent_window) = if own_window {
            (None, x11::window_handle(&window).unwrap_or_default())
        } else {
            let embedded = Embedded::new(&window).ok_or(NotX11)?;
            embedded.reparent(request.parent);
            (Some(embedded), format!("x11:{:x}", request.parent))
        };

        let view = Rc::new(View {
            passkeys: Passkeys::new(&web, &parent_window),
            window,
            web,
            own_window,
            embedded: RefCell::new(embedded),
            exported: RefCell::default(),
            group: RefCell::default(),
            visible: Cell::new(false),
            content_visible: Cell::new(true),
            store,
            outbox,
            diagnostics,
            policies: RefCell::default(),
            last_policy: Cell::new(0),
            navigation: Cell::new(0),
        });
        view.connect_window();
        view.connect_engine();
        if view.diagnostics.enabled() {
            view.connect_diagnostics(&content);
        }

        if !own_window {
            view.window.present();
        }
        let child = view.embedded.borrow().as_ref().map_or(0, Embedded::xid);
        view.diagnostics.record(Diag::Created, width, height);
        view.diagnostics.record(Diag::Child, 0, child);
        view.send(Event::Ready { child }, 0);
        Ok(view)
    }

    fn send(&self, event: Event<'_>, id: u32) {
        // Oversized engine strings cannot be framed; the peer misses the event.
        let _ = self.outbox.send(event, id);
    }

    fn connect_window(self: &Rc<Self>) {
        if let Some(surface) = self.window.surface() {
            surface.connect_layout(clone!(
                #[weak(rename_to = view)]
                self,
                move |_, width, height| {
                    view.diagnostics.record(Diag::Allocated, width, height);
                    if let Some(embedded) = view.embedded.borrow().as_ref() {
                        embedded.restore_origin();
                    }
                }
            ));
        }

        // Foreign parents never hand keyboard focus to the child themselves.
        let presses = gtk4::GestureClick::builder()
            .button(0)
            .propagation_phase(gtk4::PropagationPhase::Capture)
            .build();
        presses.connect_pressed(clone!(
            #[weak(rename_to = view)]
            self,
            move |_, _, _, _| {
                if let Some(embedded) = view.embedded.borrow().as_ref() {
                    embedded.claim_focus();
                }
            }
        ));
        self.window.add_controller(presses);

        if self.own_window {
            self.window.connect_map(clone!(
                #[weak(rename_to = view)]
                self,
                move |_| view.export_handle()
            ));
            self.window.connect_unmap(clone!(
                #[weak(rename_to = view)]
                self,
                move |_| view.drop_handle()
            ));
        }
    }

    /// The portal places its dialogs over the own window by its xdg-foreign handle, which lasts
    /// as long as the window is mapped.
    fn export_handle(self: &Rc<Self>) {
        let Some(toplevel) = group::wayland_toplevel(&self.window) else { return };
        let view = Rc::downgrade(self);
        toplevel.export_handle(move |_, handle| {
            let (Some(view), Ok(handle)) = (view.upgrade(), handle) else { return };
            if view.window.is_mapped() {
                view.passkeys.set_parent(&format!("wayland:{handle}"));
                view.exported.replace(Some(handle.to_owned()));
            }
        });
    }

    fn drop_handle(&self) {
        if let (Some(toplevel), Some(handle)) = (group::wayland_toplevel(&self.window), self.exported.take()) {
            toplevel.drop_exported_handle(&handle);
            self.passkeys.set_parent("");
        }
    }

    fn connect_engine(self: &Rc<Self>) {
        let web = &self.web;
        web.connect_decide_policy(clone!(
            #[weak(rename_to = view)]
            self,
            #[upgrade_or]
            false,
            move |_, decision, kind| view.decide_policy(decision, kind)
        ));
        web.connect_load_changed(clone!(
            #[weak(rename_to = view)]
            self,
            move |_, event| view.load_changed(event)
        ));
        web.connect_load_failed(clone!(
            #[weak(rename_to = view)]
            self,
            #[upgrade_or]
            false,
            move |_, _, _, error| {
                let code = error.code();
                view.send(Event::LoadFailed { kind: classify(error), code }, view.navigation.get());
                // Suppress the engine's error page; the client renders failures.
                true
            }
        ));
        web.connect_load_failed_with_tls_errors(clone!(
            #[weak(rename_to = view)]
            self,
            #[upgrade_or]
            false,
            move |_, _, _, flags| {
                view.diagnostics.record(Diag::TlsFlags, ErrorKind::Tls as u32, flags.bits());
                // Let `load-failed` report the rejection.
                false
            }
        ));
        web.connect_estimated_load_progress_notify(clone!(
            #[weak(rename_to = view)]
            self,
            move |web| {
                let millionths = (web.estimated_load_progress().clamp(0.0, 1.0) * 1e6).round() as u32;
                view.send(Event::LoadProgress(millionths), view.navigation.get());
            }
        ));
        web.connect_uri_notify(clone!(
            #[weak(rename_to = view)]
            self,
            move |web| view.send(Event::UriChanged(web.uri().as_deref().unwrap_or("")), view.navigation.get())
        ));
        web.connect_web_process_terminated(clone!(
            #[weak(rename_to = view)]
            self,
            move |_, reason| {
                view.passkeys.cancel();
                view.diagnostics.record(Diag::RendererTerminated, 0, reason.into_glib());
            }
        ));
        web.connect_user_message_received(clone!(
            #[weak(rename_to = view)]
            self,
            #[upgrade_or]
            false,
            move |_, message| view.passkeys.message(message)
        ));
    }

    fn connect_diagnostics(self: &Rc<Self>, content: &UserContentManager) {
        content.add_script(&UserScript::new(
            include_str!("script-events.js"),
            UserContentInjectedFrames::TopFrame,
            UserScriptInjectionTime::Start,
            &[],
            &[],
        ));
        content.register_script_message_handler(SCRIPT_HANDLER, None);
        let diagnostics = self.diagnostics.clone();
        content.connect_script_message_received(Some(SCRIPT_HANDLER), move |_, value| {
            diagnostics.record(Diag::Script, 0, value.to_int32().clamp(0, 3));
        });

        let diagnostics = self.diagnostics.clone();
        self.web.connect_resource_load_started(move |_, resource, request| {
            diagnostics.record(Diag::RequestScheme, 0, scheme_category(request.uri().as_deref()));
            watch_resource(resource, &diagnostics);
        });
    }

    fn decide_policy(self: &Rc<Self>, decision: &PolicyDecision, kind: PolicyDecisionType) -> bool {
        let id = self.next_policy_id();
        let sent = match kind {
            PolicyDecisionType::NavigationAction => self.navigation_policy(decision, id),
            PolicyDecisionType::Response => self.response_policy(decision, id),
            // Popups are unsupported.
            _ => false,
        };
        if !sent {
            decision.ignore();
            return true;
        }

        let timeout = glib::timeout_add_local_once(POLICY_TIMEOUT, {
            let decision = decision.clone();
            let view = Rc::downgrade(self);
            move || {
                if let Some(view) = view.upgrade() {
                    view.policies.borrow_mut().remove(&id);
                }
                decision.ignore();
            }
        });
        self.policies.borrow_mut().insert(id, Pending { decision: decision.clone(), timeout });
        true
    }

    fn navigation_policy(&self, decision: &PolicyDecision, id: u32) -> bool {
        let Some(action) = decision
            .downcast_ref::<NavigationPolicyDecision>()
            .and_then(NavigationPolicyDecision::navigation_action)
        else {
            return false;
        };
        let Some(request) = action.request() else { return false };
        let navigation_type = match action.navigation_type() {
            NavigationType::Other => NAVIGATION_OTHER,
            other => other.into_glib() as u32,
        };
        let uri = request.uri().unwrap_or_default();
        let method = request.http_method().unwrap_or_else(|| "GET".into());
        self.outbox.send(Event::Policy { navigation_type, uri: &uri, method: &method }, id).is_ok()
    }

    fn response_policy(&self, decision: &PolicyDecision, id: u32) -> bool {
        let Some(decision) = decision.downcast_ref::<ResponsePolicyDecision>() else { return false };
        let Some(response) = decision.response() else { return false };
        let main = decision.is_main_frame_main_resource();
        let flags = if main { RESPONSE_MAIN } else { 0 }
            | if decision.is_mime_type_supported() { RESPONSE_MIME_SUPPORTED } else { 0 };
        let status = response.status_code();
        let mime = response.mime_type().unwrap_or_default();
        if main {
            self.diagnostics.record(Diag::MainResponse, status, mime_category(&mime));
        }

        let mut headers = Vec::new();
        let mut content_length = UNKNOWN_LENGTH;
        if let Some(fields) = response.http_headers() {
            fields.foreach(|name, value| headers.push((name.to_owned(), value.to_owned())));
            if let Some(length) = fields.one("Content-Length").and_then(|value| value.trim().parse().ok()) {
                content_length = length;
            }
        }
        let uri = response.uri().unwrap_or_default();
        let event = Event::ResponsePolicy { flags, status, content_length, uri: &uri, mime: &mime, headers: &headers };
        self.outbox.send(event, id).is_ok()
    }

    fn next_policy_id(&self) -> u32 {
        let id = self.last_policy.get().wrapping_add(1).max(1);
        self.last_policy.set(id);
        id
    }

    fn load_changed(self: &Rc<Self>, event: LoadEvent) {
        let stage = event.into_glib() as u32;
        self.diagnostics.record(Diag::LoadStage, 0, stage);
        self.send(Event::LoadChanged(stage), self.navigation.get());
        match event {
            LoadEvent::Started => self.passkeys.cancel(),
            LoadEvent::Finished if self.diagnostics.enabled() => self.probe(),
            _ => {}
        }
    }

    pub fn store(&self) -> &Rc<Store> {
        &self.store
    }

    pub fn probe(self: &Rc<Self>) {
        let (web, diagnostics) = (self.web.clone(), self.diagnostics.clone());
        glib::spawn_future_local(async move { probe::run(&web, &diagnostics).await });
    }

    pub fn redraw(&self) {
        self.web.queue_draw();
    }

    pub fn load_uri(&self, navigation: u32, uri: &str) {
        self.navigation.set(navigation);
        self.web.load_uri(uri);
    }

    pub fn load_html(&self, navigation: u32, base: &str, html: &str) {
        self.diagnostics.record(Diag::HtmlLength, 0, html.len() as i64);
        self.navigation.set(navigation);
        self.web.load_html(html, Some(base));
    }

    pub fn load_request(&self, navigation: u32, uri: &str, headers: &[(http::HeaderName, http::HeaderValue)]) {
        self.diagnostics.record(Diag::HeaderCount, 0, headers.len() as i64);
        let request = URIRequest::new(uri);
        if let Some(fields) = request.http_headers() {
            for (name, value) in headers {
                fields.append(name.as_str(), value.to_str().expect("decoded headers are text"));
            }
        }
        self.navigation.set(navigation);
        self.web.load_request(&request);
    }

    pub fn decide(&self, id: u32, decision: Decision) {
        // Late replies to timed-out or finished policies are ignored.
        let Some(pending) = self.policies.borrow_mut().remove(&id) else { return };
        pending.timeout.remove();
        self.diagnostics.record(Diag::Decided, 0, decision as u32);
        if decision.allows() {
            pending.decision.use_();
        } else {
            pending.decision.ignore();
        }
    }

    pub fn resize(&self, width: u32, height: u32) {
        let (width, height) = (size(width), size(height));
        self.diagnostics.record(Diag::Resized, width, height);
        if self.own_window {
            self.web.set_size_request(width, height);
        } else {
            self.window.set_default_size(width, height);
        }
    }

    pub fn has_own_window(&self) -> bool {
        self.own_window
    }

    /// Moves the page into the window shared by the views of the client's toplevel, which stays
    /// over that toplevel as a sheet or dialog of it would. An empty handle (the client window is
    /// unmapped) keeps the current window. Without xdg-foreign the view keeps a window of its own.
    pub fn set_transient_for(self: &Rc<Self>, groups: &Groups, handle: &str) {
        let current = self.group.borrow().as_ref().map(|group| group.handle().to_owned());
        if handle.is_empty() || current.as_deref() == Some(handle) || group::wayland_toplevel(&self.window).is_none() {
            return;
        }

        match self.group.take() {
            Some(old) => old.remove(&self.web),
            None => {
                self.window.set_visible(false);
                self.window.set_child(None::<&gtk4::Widget>);
            }
        }
        let group = groups.join(handle);
        let view = Rc::downgrade(self);
        group.add(
            &self.web,
            Box::new(move |parent| {
                if let Some(view) = view.upgrade() {
                    view.passkeys.set_parent(parent);
                }
            }),
        );
        group.set_content_visible(&self.web, self.content_visible.get());
        group.set_visible(&self.web, self.visible.get());
        self.group.replace(Some(group));
    }

    pub fn set_visible(&self, visible: bool) {
        self.visible.set(visible);
        if let Some(group) = self.group.borrow().as_ref() {
            group.set_visible(&self.web, visible);
        } else if visible {
            self.window.present();
        } else {
            self.window.set_visible(false);
        }
    }

    /// A hidden client view leaves its window in place and reveals the views below it; its page
    /// keeps loading and running.
    pub fn set_content_visible(&self, visible: bool) {
        self.content_visible.set(visible);
        match self.group.borrow().as_ref() {
            Some(group) => group.set_content_visible(&self.web, visible),
            None => self.web.set_opacity(if visible { 1.0 } else { 0.0 }),
        }
    }

    pub fn set_application_name(&self, name: &str) {
        let Some(settings) = WebViewExt::settings(&self.web) else { return };
        // Unset restores the engine's default agent.
        settings.set_user_agent(None);
        if !name.is_empty() {
            let agent = format!("{} {name}", settings.user_agent().unwrap_or_default());
            settings.set_user_agent(Some(&agent));
        }
    }

    pub fn record_client_event(&self, code: u32) {
        self.diagnostics.record(Diag::ClientEvent, 0, code);
    }

    /// Cancels pending work and destroys the native window.
    pub fn close(&self) {
        self.passkeys.cancel();
        for (_, pending) in self.policies.borrow_mut().drain() {
            pending.timeout.remove();
            pending.decision.ignore();
        }
        if let Some(group) = self.group.take() {
            group.remove(&self.web);
        }
        match self.embedded.borrow_mut().take() {
            Some(embedded) => embedded.destroy(self.window.clone()),
            None if self.own_window => self.window.destroy(),
            None => {}
        }
    }
}

impl Drop for View {
    fn drop(&mut self) {
        self.close();
    }
}

fn size(value: u32) -> i32 {
    value.clamp(1, i32::MAX as u32) as i32
}

fn watch_resource(resource: &WebResource, diagnostics: &Diagnostics) {
    resource.connect_finished(clone!(
        #[strong]
        diagnostics,
        move |resource| {
            if let Some(response) = resource.response() {
                let mime = response.mime_type().unwrap_or_default();
                diagnostics.record(Diag::ResourceResponse, response.status_code(), mime_category(&mime));
            }
        }
    ));
    resource.connect_failed(clone!(
        #[strong]
        diagnostics,
        move |_, error| diagnostics.record(Diag::ResourceError, classify(error) as u32, error.code())
    ));
}

fn classify(error: &glib::Error) -> ErrorKind {
    use gio::IOErrorEnum;
    use webkit6::{NetworkError, PolicyError};

    if error.matches(NetworkError::Cancelled)
        || error.matches(PolicyError::FrameLoadInterruptedByPolicyChange)
        || error.matches(IOErrorEnum::Cancelled)
    {
        ErrorKind::Cancelled
    } else if error.is::<NetworkError>() {
        ErrorKind::Network
    } else if error.is::<PolicyError>() {
        ErrorKind::Policy
    } else if error.is::<gio::TlsError>() {
        ErrorKind::Tls
    } else if error.is::<IOErrorEnum>() {
        ErrorKind::Io
    } else {
        ErrorKind::Other
    }
}

fn scheme_category(uri: Option<&str>) -> u32 {
    match uri.and_then(glib::Uri::peek_scheme).as_deref() {
        Some("http") => 1,
        Some("https") => 2,
        Some("about") => 3,
        Some("file") => 4,
        Some("data") => 5,
        _ => 0,
    }
}

fn mime_category(mime: &str) -> u32 {
    match mime {
        "text/html" | "application/xhtml+xml" => 1,
        "application/json" => 2,
        "text/css" => 4,
        _ if mime.ends_with("+json") => 2,
        _ if mime.contains("javascript") || mime.contains("ecmascript") => 3,
        _ => 0,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn categorizes_resources() {
        assert_eq!(scheme_category(Some("https://a.test/")), 2);
        assert_eq!(scheme_category(Some("blob:x")), 0);
        assert_eq!(mime_category("text/javascript"), 3);
        assert_eq!(mime_category("application/ld+json"), 2);
    }
}
