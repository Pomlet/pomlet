//! One embedded WebKit view and its protocol events.
//! Events carry numbers and engine-provided strings only; nothing is logged.

use std::cell::{Cell, RefCell};
use std::collections::HashMap;
use std::rc::Rc;
use std::sync::{Arc, Mutex};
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
use crate::keymap;
use crate::passkeys::Passkeys;
use crate::probe;
use crate::protocol::{
    Create, Cursor, Decision, ErrorKind, Event, MAX_FRAME_PIXELS, NAVIGATION_OTHER, RESPONSE_MAIN,
    RESPONSE_MIME_SUPPORTED, UNKNOWN_LENGTH,
};
use crate::stage::{self, Canvas, Input, Note, Rect, Stage};
use crate::store::Store;
use crate::x11::Embedded;

const POLICY_TIMEOUT: Duration = Duration::from_secs(30);
const SCRIPT_HANDLER: &str = "pomletScript";
/// Queued output above which a staged view holds back its next frame.
const MAX_QUEUED: usize = 8 << 20;
const QUEUE_POLL: Duration = Duration::from_millis(4);

#[derive(Debug, thiserror::Error)]
#[error("the view has neither an X11 parent nor a stage")]
pub struct NotX11;

/// A view rendered on the stage, whose pixels and input go through the client.
struct Staging {
    stage: Rc<Stage>,
    key: u32,
    canvas: Arc<Mutex<Canvas>>,
    /// A frame waits for the outbox to drain.
    waiting: Cell<bool>,
}

struct Pending {
    decision: PolicyDecision,
    timeout: glib::SourceId,
}

pub struct View {
    window: gtk4::Window,
    web: WebView,
    embedded: RefCell<Option<Embedded>>,
    staging: Option<Staging>,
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
        stage: Option<&Rc<Stage>>,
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
        let stage = match (request.parent, stage) {
            (0, None) => return Err(NotX11),
            (0, Some(stage)) => Some(stage.clone()),
            _ => None,
        };
        let window = gtk4::Window::builder().child(&web).decorated(false).build();
        if let Some(stage) = &stage {
            window.set_display(stage.display());
        }
        window.set_default_size(width, height);
        WidgetExt::realize(&window);

        // The portal's dialogs go over the embedding parent, or over the client's window once it
        // names it.
        let (embedded, parent_window) = match stage {
            Some(_) => (None, String::new()),
            None => {
                let embedded = Embedded::new(&window).ok_or(NotX11)?;
                embedded.reparent(request.parent);
                (Some(embedded), format!("x11:{:x}", request.parent))
            }
        };

        let view = Rc::new_cyclic(|weak: &std::rc::Weak<View>| {
            let staging = stage.map(|stage| {
                let weak = weak.clone();
                let (key, canvas) = stage.attach(Box::new(move |note| {
                    if let Some(view) = weak.upgrade() {
                        view.note(note);
                    }
                }), (width, height));
                window.set_title(Some(&stage::title(key)));
                Staging { stage, key, canvas, waiting: Cell::new(false) }
            });
            View {
                passkeys: Passkeys::new(&web, &parent_window),
                window,
                web,
                embedded: RefCell::new(embedded),
                staging,
                store,
                outbox,
                diagnostics,
                policies: RefCell::default(),
                last_policy: Cell::new(0),
                navigation: Cell::new(0),
            }
        });
        view.connect_window();
        view.connect_engine();
        if view.diagnostics.enabled() {
            view.connect_diagnostics(&content);
        }

        view.window.present();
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
        if let Some(staging) = &self.staging {
            staging.stage.send(Input::Resize(staging.key, width, height));
        } else {
            self.window.set_default_size(width, height);
        }
    }

    /// The portal places its dialogs over the client's window by its xdg-foreign handle; empty
    /// while the window is unmapped.
    /// An embedded X11 view's portal parent is its X11 parent; the handle names a Wayland one.
    pub fn set_transient_for(&self, handle: &str) {
        if self.staging.is_none() {
            return;
        }
        let parent = if handle.is_empty() { String::new() } else { format!("wayland:{handle}") };
        self.passkeys.set_parent(&parent);
    }

    pub fn input(&self, input: impl FnOnce(u32) -> Option<Input>) {
        if let Some(staging) = &self.staging {
            if let Some(input) = input(staging.key) {
                staging.stage.send(input);
            }
        }
    }

    pub fn pointer(&self, x: i32, y: i32) {
        self.input(|key| Some(Input::Pointer(key, x as f64, y as f64)));
    }

    pub fn button(&self, button: u32, pressed: bool) {
        // BTN_LEFT, BTN_RIGHT, BTN_MIDDLE, then BTN_SIDE and on; Cocoa numbers them 0, 1, 2, ...
        let code = 0x110 + button.min(7);
        self.input(|key| Some(Input::Button(key, code, pressed)));
    }

    pub fn pointer_left(&self) {
        self.input(|key| Some(Input::Leave(key)));
    }

    /// Cocoa scrolls content down for positive deltas; Wayland scrolls it up.
    pub fn scroll(&self, precise: bool, dx: i32, dy: i32) {
        let (dx, dy) = (-dx as f64 / 1000.0, -dy as f64 / 1000.0);
        self.input(|key| Some(Input::Scroll { key, precise, dx, dy }));
    }

    pub fn key(&self, code: u32, pressed: bool) {
        self.input(|key| Some(Input::Key(key, keymap::evdev(code)?, pressed)));
    }

    pub fn focus(&self, focused: bool) {
        self.input(|key| Some(Input::Focus(key, focused)));
    }

    pub fn set_draws_background(&self, draws: bool) {
        let alpha = if draws { 1.0 } else { 0.0 };
        self.web.set_background_color(&gtk4::gdk::RGBA::new(1.0, 1.0, 1.0, alpha));
    }

    fn note(self: &Rc<Self>, note: Note) {
        match note {
            Note::Damaged => self.send_frame(),
            Note::Cursor(shape) => {
                let cursor = match shape {
                    1 => Cursor::PointingHand,
                    2 => Cursor::IBeam,
                    3 => Cursor::Crosshair,
                    4 => Cursor::NotAllowed,
                    5 => Cursor::OpenHand,
                    6 => Cursor::ClosedHand,
                    7 => Cursor::ResizeLeftRight,
                    8 => Cursor::ResizeUpDown,
                    9 => Cursor::Hidden,
                    _ => Cursor::Arrow,
                };
                self.send(Event::Cursor(cursor), 0);
            }
        }
    }

    /// Sends the canvas's damage once the client has read what is queued.
    fn send_frame(self: &Rc<Self>) {
        let Some(staging) = &self.staging else { return };
        if staging.waiting.get() {
            return;
        }
        if self.outbox.queued() > MAX_QUEUED {
            staging.waiting.set(true);
            let view = Rc::downgrade(self);
            glib::timeout_add_local_once(QUEUE_POLL, move || {
                if let Some(view) = view.upgrade() {
                    view.staging.as_ref().expect("only staged views wait").waiting.set(false);
                    view.send_frame();
                }
            });
            return;
        }

        let (width, height, stripes) = {
            let mut canvas = staging.canvas.lock().unwrap();
            canvas.notified = false;
            let damage = std::mem::take(&mut canvas.dirty).intersection(canvas.bounds());
            if damage.is_empty() {
                return;
            }
            let rows = (MAX_FRAME_PIXELS / (damage.width as usize * 4)).max(1) as i32;
            let stripes: Vec<(Rect, Vec<u8>)> = (damage.y..damage.y + damage.height)
                .step_by(rows as usize)
                .map(|y| {
                    let stripe = Rect { y, height: rows.min(damage.y + damage.height - y), ..damage };
                    (stripe, canvas.copy(stripe))
                })
                .collect();
            (canvas.width as u32, canvas.height as u32, stripes)
        };
        for (rect, pixels) in &stripes {
            let (x, y, w, h) = (rect.x as u32, rect.y as u32, rect.width as u32, rect.height as u32);
            self.send(Event::Frame { width, height, x, y, w, h, pixels }, 0);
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
        if let Some(staging) = &self.staging {
            staging.stage.detach(staging.key);
        }
        match self.embedded.borrow_mut().take() {
            Some(embedded) => embedded.destroy(self.window.clone()),
            None if self.staging.is_some() => self.window.destroy(),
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
