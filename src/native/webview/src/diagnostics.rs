//! Optional numeric status records (`DARLING_NATIVE_WEBVIEW_DIAGNOSTIC_FILE`).
//! Records never contain strings from requests, errors or pages.

use std::cell::{Cell, RefCell};
use std::fs::{File, OpenOptions};
use std::io::Write;
use std::os::unix::fs::{MetadataExt, OpenOptionsExt};
use std::rc::Rc;

use serde::Serialize;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(u32)]
pub enum Diag {
    TlsFlags = 5,
    RendererTerminated = 6,
    Decided = 7,
    LoadStage = 8,
    HtmlLength = 10,
    HeaderCount = 11,
    Created = 14,
    Resized = 15,
    Allocated = 16,
    Child = 17,
    Script = 18,
    MainResponse = 19,
    RequestScheme = 20,
    ResourceError = 21,
    ResourceResponse = 22,
    ClientEvent = 23,
    WhiteSamples = 24,
    PageFlags = 25,
    SnapshotFailure = 26,
    ClearRequest = 27,
    ClearResult = 28,
    EmailCenter = 29,
}

impl Diag {
    fn is_render(self) -> bool {
        matches!(self, Diag::WhiteSamples | Diag::PageFlags | Diag::SnapshotFailure | Diag::EmailCenter)
    }
}

const ORDINARY_BUDGET: u32 = 64;
const RENDER_BUDGET: u32 = 24;

#[derive(Serialize)]
struct Record {
    event: u32,
    domain: i64,
    code: i64,
}

pub struct Log(RefCell<File>);

impl Log {
    /// Opens the configured file if it is a private regular file of this user.
    pub fn from_environment() -> Option<Rc<Log>> {
        let path = std::env::var_os("DARLING_NATIVE_WEBVIEW_DIAGNOSTIC_FILE")?;
        let file = OpenOptions::new()
            .append(true)
            .create(true)
            .mode(0o600)
            .custom_flags(rustix::fs::OFlags::NOFOLLOW.bits() as i32)
            .open(path)
            .ok()?;
        let metadata = file.metadata().ok()?;
        let private = metadata.is_file()
            && metadata.uid() == rustix::process::getuid().as_raw()
            && metadata.mode() & 0o077 == 0;
        private.then(|| Rc::new(Log(RefCell::new(file))))
    }
}

/// One client's bounded share of the log.
#[derive(Clone, Default)]
pub struct Diagnostics(Option<Rc<Budget>>);

struct Budget {
    log: Rc<Log>,
    ordinary: Cell<u32>,
    render: Cell<u32>,
}

impl Diagnostics {
    pub fn new(log: Option<Rc<Log>>) -> Self {
        Diagnostics(log.map(|log| Rc::new(Budget { log, ordinary: Cell::new(0), render: Cell::new(0) })))
    }

    pub fn enabled(&self) -> bool {
        self.0.is_some()
    }

    pub fn render_budget_left(&self) -> bool {
        self.0.as_ref().is_some_and(|budget| budget.render.get() < RENDER_BUDGET)
    }

    pub fn record(&self, event: Diag, domain: impl Into<i64>, code: impl Into<i64>) {
        let Some(budget) = &self.0 else { return };
        let (used, limit) = if event.is_render() {
            (&budget.render, RENDER_BUDGET)
        } else {
            (&budget.ordinary, ORDINARY_BUDGET)
        };
        if used.get() >= limit {
            return;
        }
        used.set(used.get() + 1);

        let record = Record { event: event as u32, domain: domain.into(), code: code.into() };
        let mut line = serde_json::to_vec(&record).expect("numeric records serialize");
        line.push(b'\n');
        let _ = budget.log.0.borrow_mut().write_all(&line);
    }
}
