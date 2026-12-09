//! Shared engine state and one protocol session per client.

use std::cell::RefCell;
use std::path::PathBuf;
use std::rc::{Rc, Weak};

use webkit6::WebContext;
use webkit6::prelude::*;

use crate::connection::{self, Outbox, ReadError};
use crate::diagnostics::{Diag, Diagnostics, Log};
use crate::protocol::{self, Command, DataMask, Event, ProtocolError};
use crate::stage::Stage;
use crate::store::{Store, StoreError, Stores};
use crate::view::{NotX11, View};

const EXTENSIONS: &str = "web-process-extensions";

/// The engine state every session shares.
pub struct Host {
    context: WebContext,
    stores: Stores,
    log: Option<Rc<Log>>,
    views: RefCell<Vec<Weak<View>>>,
    /// Renders views offscreen on Wayland, where they cannot be embedded.
    stage: Option<Rc<Stage>>,
}

impl Host {
    pub fn new(data_directory: Option<PathBuf>) -> Rc<Host> {
        let context = WebContext::new();
        let extensions = std::env::current_exe().ok().and_then(|exe| Some(exe.parent()?.join(EXTENSIONS)));
        if let Some(extensions) = extensions {
            context.add_path_to_sandbox(&extensions, true);
            context.connect_initialize_web_process_extensions(move |context| {
                context.set_web_process_extensions_directory(&extensions.to_string_lossy());
                context.set_web_process_extensions_initialization_user_data(&include_str!("../passkey.js").to_variant());
            });
        }
        Rc::new(Host {
            context,
            stores: Stores::new(data_directory),
            log: Log::from_environment(),
            views: RefCell::default(),
            stage: Stage::start(),
        })
    }

    pub fn views(&self) -> Vec<Rc<View>> {
        self.views.borrow().iter().filter_map(Weak::upgrade).collect()
    }

    fn adopt(&self, view: &Rc<View>) {
        let mut views = self.views.borrow_mut();
        views.retain(|view| view.strong_count() > 0);
        views.push(Rc::downgrade(view));
    }
}

/// Anything that makes the peer untrustworthy ends its session.
#[derive(Debug, thiserror::Error)]
pub enum Violation {
    #[error(transparent)]
    Read(#[from] ReadError),
    #[error(transparent)]
    Protocol(#[from] ProtocolError),
    #[error(transparent)]
    Store(#[from] StoreError),
    #[error(transparent)]
    View(#[from] NotX11),
    #[error("opcode {0} is not valid in this session state")]
    State(u32),
}

enum State {
    Idle,
    Lease(Rc<Store>),
    View(Rc<View>),
}

struct Session {
    host: Rc<Host>,
    outbox: Outbox,
    diagnostics: Diagnostics,
    state: State,
    application_name: Option<String>,
    cancellable: gio::Cancellable,
    clears: Vec<glib::JoinHandle<()>>,
}

/// Serves one client until it closes, disconnects or violates the protocol.
pub async fn serve(host: Rc<Host>, connection: gio::SocketConnection) -> Result<(), Violation> {
    let (reader, outbox) = connection::split(connection);
    let mut session = Session {
        diagnostics: Diagnostics::new(host.log.clone()),
        host,
        outbox,
        state: State::Idle,
        application_name: None,
        cancellable: gio::Cancellable::new(),
        clears: Vec::new(),
    };

    let result = async {
        while let Some(frame) = reader.next().await? {
            let command = protocol::decode(frame.opcode, &frame.payload)?;
            if !session.apply(command, frame.opcode, frame.id)? {
                break;
            }
        }
        Ok(())
    }
    .await;

    session.end();
    result
}

impl Session {
    /// Returns false once the client asked to close.
    fn apply(&mut self, command: Command, opcode: u32, id: u32) -> Result<bool, Violation> {
        let (view, command) = match (&self.state, command) {
            (_, Command::Close) => return Ok(false),
            (State::Idle, Command::Create(request)) => {
                let store = self.host.stores.lease(request.store)?;
                let view = View::create(&self.host.context, self.host.stage.as_ref(), store, &request, self.outbox.clone(), self.diagnostics.clone())?;
                if let Some(name) = &self.application_name {
                    view.set_application_name(name);
                }
                self.host.adopt(&view);
                self.state = State::View(view);
                return Ok(true);
            }
            (State::Idle, Command::StoreOpen(key)) => {
                self.state = State::Lease(self.host.stores.lease(key)?);
                return Ok(true);
            }
            (State::Lease(store), Command::StoreClear { mask, since_us }) => {
                self.clear(store.clone(), mask, since_us, id);
                return Ok(true);
            }
            (State::View(view), Command::StoreClear { mask, since_us }) => {
                self.clear(view.store().clone(), mask, since_us, id);
                return Ok(true);
            }
            (state, Command::ApplicationName(name)) => {
                if let State::View(view) = state {
                    view.set_application_name(&name);
                }
                self.application_name = Some(name);
                return Ok(true);
            }
            (State::View(view), command) => (view.clone(), command),
            _ => return Err(Violation::State(opcode)),
        };

        match command {
            Command::LoadUri(uri) => view.load_uri(id, &uri),
            Command::LoadHtml { base, html } => view.load_html(id, &base, &html),
            Command::LoadRequest { uri, headers } => view.load_request(id, &uri, &headers),
            Command::Decide(decision) => view.decide(id, decision),
            Command::Resize { width, height } => view.resize(width, height),
            Command::ClientEvent(code) => view.record_client_event(code),
            Command::TransientFor(handle) => view.set_transient_for(&handle),
            Command::Pointer { x, y } => view.pointer(x, y),
            Command::Button { button, pressed } => view.button(button, pressed),
            Command::PointerLeft => view.pointer_left(),
            Command::Scroll { precise, dx, dy } => view.scroll(precise, dx, dy),
            Command::Key { code, pressed } => view.key(code, pressed),
            Command::Focus(focused) => view.focus(focused),
            Command::DrawsBackground(draws) => view.set_draws_background(draws),
            _ => return Err(Violation::State(opcode)),
        }
        Ok(true)
    }

    fn clear(&mut self, store: Rc<Store>, mask: DataMask, since_us: u64, id: u32) {
        let scope = u32::from(since_us != 0);
        self.diagnostics.record(Diag::ClearRequest, mask.bits(), scope);

        let (outbox, diagnostics, cancellable) = (self.outbox.clone(), self.diagnostics.clone(), self.cancellable.clone());
        self.clears.push(glib::spawn_future_local(async move {
            let outcome = store.clear(mask, since_us, &cancellable).await;
            diagnostics.record(Diag::ClearResult, 0, outcome as u32);
            let _ = outbox.send(Event::StoreCleared(outcome), id);
        }));
    }

    /// Cancels pending work, releases the view or lease and hangs up.
    fn end(&mut self) {
        self.cancellable.cancel();
        for clear in self.clears.drain(..) {
            clear.abort();
        }
        self.state = State::Idle;
        self.outbox.close();
    }
}
