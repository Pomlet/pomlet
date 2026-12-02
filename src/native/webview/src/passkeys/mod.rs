//! UI-process side of the passkey bridge.
//!
//! The web-process extension forwards WebAuthn calls of a secure main
//! document as user messages. Each view runs at most one ceremony and one
//! coalesced capability query; navigation, renderer death and close cancel
//! them. Before touching the portal the requesting document must still be
//! current.

mod origin;
mod portal;

use std::cell::{Cell, RefCell};
use std::rc::Rc;

use futures_util::FutureExt;
use futures_util::future::{LocalBoxFuture, Shared};
use glib::prelude::*;
use webkit6::prelude::*;
use webkit6::{UserMessage, WebView};

pub use origin::Origin;
use portal::{Ceremony, Failure, Operation};

/// Message names shared with the extension (`extension/src/lib.rs`).
pub const REQUEST: &str = "pomlet.webauthn";
pub const CANCEL: &str = "pomlet.webauthn.cancel";
pub const CURRENT: &str = "pomlet.webauthn.current";

const MAX_REQUEST: usize = 65536;

#[derive(Clone)]
pub struct Passkeys(Rc<Inner>);

struct Inner {
    view: glib::WeakRef<WebView>,
    /// The view's window for the portal: "x11:XID", "wayland:HANDLE" or "".
    parent_window: RefCell<String>,
    ceremony: RefCell<Option<Active>>,
    capabilities: RefCell<Option<Shared<LocalBoxFuture<'static, String>>>>,
    tokens: Cell<u64>,
}

struct Active {
    request: u32,
    generation: u64,
    cancellable: gio::Cancellable,
}

type Reply = Result<String, Failure>;

impl Passkeys {
    pub fn new(view: &WebView, parent_window: &str) -> Self {
        Passkeys(Rc::new(Inner {
            view: view.downgrade(),
            parent_window: RefCell::new(parent_window.to_owned()),
            ceremony: RefCell::default(),
            capabilities: RefCell::default(),
            tokens: Cell::new(0),
        }))
    }

    /// Handles bridge messages; returns false for unrelated messages.
    pub fn message(&self, message: &UserMessage) -> bool {
        let parameters = message.parameters();
        match message.name().as_deref() {
            Some(REQUEST) => {
                let Some((operation, json, origin, request, generation)) =
                    parameters.and_then(|value| value.get::<(String, String, String, u32, u64)>())
                else {
                    reply(message, Err(Failure::NotAllowed));
                    return true;
                };
                let inner = self.0.clone();
                let message = message.clone();
                glib::spawn_future_local(async move {
                    let result = inner.request(&operation, &json, &origin, request, generation).await;
                    reply(&message, result);
                });
                true
            }
            Some(CANCEL) => {
                if let Some((request, generation)) = parameters.and_then(|value| value.get::<(u32, u64)>()) {
                    let ceremony = self.0.ceremony.borrow();
                    if let Some(active) = ceremony.as_ref().filter(|active| (active.request, active.generation) == (request, generation)) {
                        active.cancellable.cancel();
                    }
                }
                true
            }
            _ => false,
        }
    }

    /// Later ceremonies place their dialogs over this window.
    pub fn set_parent(&self, parent_window: &str) {
        self.0.parent_window.replace(parent_window.to_owned());
    }

    pub fn cancel(&self) {
        if let Some(active) = self.0.ceremony.borrow().as_ref() {
            active.cancellable.cancel();
        }
    }
}

fn reply(message: &UserMessage, result: Reply) {
    let (ok, error, json) = match result {
        Ok(json) => (true, "", json),
        Err(failure) => (false, failure.name(), String::new()),
    };
    message.send_reply(&UserMessage::new(REQUEST, Some(&(ok, error, json).to_variant())));
}

/// Clears the view's ceremony slot when the ceremony ends.
struct Slot<'a>(&'a Inner);

impl Drop for Slot<'_> {
    fn drop(&mut self) {
        self.0.ceremony.borrow_mut().take();
    }
}

impl Inner {
    fn current_origin(&self, claimed: &str) -> Result<Origin, Failure> {
        let view = self.view.upgrade().ok_or(Failure::Abort)?;
        let origin = view.uri().as_deref().and_then(Origin::of).ok_or(Failure::Security)?;
        if origin.serialized == claimed { Ok(origin) } else { Err(Failure::Security) }
    }

    async fn request(self: Rc<Self>, operation: &str, json: &str, origin: &str, request: u32, generation: u64) -> Reply {
        match operation {
            "get" => self.ceremony(Operation::Get, json, origin, request, generation).await,
            "create" => self.ceremony(Operation::Create, json, origin, request, generation).await,
            "capabilities" => {
                self.current_origin(origin)?;
                Ok(self.capabilities().await)
            }
            _ => Err(Failure::NotSupported),
        }
    }

    fn capabilities(&self) -> Shared<LocalBoxFuture<'static, String>> {
        let mut slot = self.capabilities.borrow_mut();
        if let Some(query) = slot.as_ref().filter(|query| query.peek().is_none()) {
            return query.clone();
        }
        let query = async {
            let capabilities = match portal::connect().await {
                Ok(bus) => portal::capabilities(&bus).await,
                Err(_) => Default::default(),
            };
            serde_json::to_string(&capabilities).expect("capabilities serialize")
        }
        .boxed_local()
        .shared();
        *slot = Some(query.clone());
        query
    }

    async fn ceremony(&self, operation: Operation, json: &str, claimed: &str, request: u32, generation: u64) -> Reply {
        let origin = self.current_origin(claimed)?;
        if json.len() > MAX_REQUEST {
            return Err(Failure::NotAllowed);
        }
        let options: serde_json::Value = serde_json::from_str(json).map_err(|_| Failure::NotAllowed)?;
        let rp_id = match operation {
            Operation::Get => options.get("rpId"),
            Operation::Create => options.get("rp").and_then(|rp| rp.get("id")),
        };
        let rp_id = match rp_id {
            None => origin.host.as_str(),
            Some(value) => value.as_str().ok_or(Failure::Security)?,
        };
        if !origin.permits(rp_id) {
            return Err(Failure::Security);
        }

        let cancellable = gio::Cancellable::new();
        {
            let mut slot = self.ceremony.borrow_mut();
            if slot.is_some() {
                return Err(Failure::NotAllowed);
            }
            *slot = Some(Active { request, generation, cancellable: cancellable.clone() });
        }
        let _slot = Slot(self);

        if !self.document_is_current(generation).await || cancellable.is_cancelled() {
            return Err(Failure::Abort);
        }
        // A navigation while asking may have replaced the document.
        self.current_origin(claimed)?;
        let bus = portal::connect().await.map_err(|_| Failure::NotSupported)?;
        let token = format!("pomlet{}", self.tokens.replace(self.tokens.get() + 1));
        let parent_window = self.parent_window.borrow().clone();
        let ceremony = Ceremony {
            operation,
            parent_window: &parent_window,
            origin: &origin.serialized,
            request_json: json,
            token: &token,
        };
        ceremony.run(&bus, &cancellable).await
    }

    async fn document_is_current(&self, generation: u64) -> bool {
        let Some(view) = self.view.upgrade() else { return false };
        let question = UserMessage::new(CURRENT, Some(&generation.to_variant()));
        let answer = view.send_message_to_page_future(&question).await;
        answer.ok().and_then(|answer| answer.parameters()).and_then(|value| value.get::<bool>()) == Some(true)
    }
}
