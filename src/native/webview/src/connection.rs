//! Asynchronous frame transport over a gio socket connection.

use std::cell::{Cell, RefCell};
use std::rc::Rc;

use futures_channel::mpsc;
use futures_util::StreamExt;
use gio::prelude::*;
use zerocopy::FromBytes;

use crate::protocol::{Event, HEADER_LEN, Header, MAX_PAYLOAD, ProtocolError};

pub struct Frame {
    pub opcode: u32,
    pub id: u32,
    pub payload: Vec<u8>,
}

#[derive(Debug, thiserror::Error)]
pub enum ReadError {
    #[error(transparent)]
    Protocol(#[from] ProtocolError),
    #[error("connection failed")]
    Io(#[from] glib::Error),
}

pub struct FrameReader {
    input: gio::InputStream,
}

impl FrameReader {
    /// Returns `None` on a clean or truncated end of stream.
    pub async fn next(&self) -> Result<Option<Frame>, ReadError> {
        let Some(header) = self.exact(vec![0; HEADER_LEN]).await? else { return Ok(None) };
        let header = Header::read_from_bytes(&header).expect("header buffer has the header size");
        let length = header.length.get() as usize;
        if length > MAX_PAYLOAD {
            return Err(ProtocolError::Oversized.into());
        }

        let Some(payload) = self.exact(vec![0; length]).await? else { return Ok(None) };
        Ok(Some(Frame { opcode: header.opcode.get(), id: header.id.get(), payload }))
    }

    async fn exact(&self, buffer: Vec<u8>) -> Result<Option<Vec<u8>>, glib::Error> {
        if buffer.is_empty() {
            return Ok(Some(buffer));
        }
        let (buffer, read, _) = self
            .input
            .read_all_future(buffer, glib::Priority::DEFAULT)
            .await
            .map_err(|(_, error)| error)?;
        Ok((read == buffer.len()).then_some(buffer))
    }
}

/// Queues outgoing frames in order; closing it drops everything still queued
/// by later senders and ends the connection once the writer drains.
#[derive(Clone)]
pub struct Outbox {
    sender: Rc<RefCell<Option<mpsc::UnboundedSender<Vec<u8>>>>>,
    /// Bytes queued but not yet written.
    queued: Rc<Cell<usize>>,
}

impl Outbox {
    pub fn send(&self, event: Event<'_>, id: u32) -> Result<(), ProtocolError> {
        let frame = event.frame(id)?;
        if let Some(sender) = self.sender.borrow().as_ref() {
            self.queued.set(self.queued.get() + frame.len());
            // A closed writer means the peer is gone; its teardown is pending.
            let _ = sender.unbounded_send(frame);
        }
        Ok(())
    }

    pub fn queued(&self) -> usize {
        self.queued.get()
    }

    pub fn close(&self) {
        self.sender.borrow_mut().take();
    }
}

/// Splits a connection into its reader and a spawned writer. The connection
/// closes once the outbox is closed and every queued frame is written.
pub fn split(connection: gio::SocketConnection) -> (FrameReader, Outbox) {
    let (sender, mut receiver) = mpsc::unbounded::<Vec<u8>>();
    let reader = FrameReader { input: connection.input_stream() };
    let queued = Rc::new(Cell::new(0));
    let written = queued.clone();
    glib::spawn_future_local(async move {
        let output = connection.output_stream();
        while let Some(frame) = receiver.next().await {
            let length = frame.len();
            if output.write_all_future(frame, glib::Priority::DEFAULT).await.is_err() {
                break;
            }
            written.set(written.get() - length);
        }
        let _ = connection.close_future(glib::Priority::DEFAULT).await;
    });
    (reader, Outbox { sender: Rc::new(RefCell::new(Some(sender))), queued })
}

/// Accepts only peers running as this user.
pub fn same_user(connection: &gio::SocketConnection) -> bool {
    let peer = connection.socket().credentials().ok().and_then(|credentials| credentials.unix_user().ok());
    peer == Some(rustix::process::getuid().as_raw())
}
