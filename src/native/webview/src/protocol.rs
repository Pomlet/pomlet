//! The framed helper protocol described in `protocol.h`.
//!
//! Every frame is a big-endian `(payload length, opcode, identifier)` header
//! followed by the payload. Decoding validates the whole payload, so the rest
//! of the helper only sees well-formed commands.

use bitflags::bitflags;
use bytes::BufMut;
use http::{HeaderName, HeaderValue};
use thiserror::Error;
use zerocopy::big_endian::{U32, U64};
use zerocopy::{FromBytes, Immutable, IntoBytes, KnownLayout, Unaligned};

pub const VERSION: u32 = 12;
/// Bytes of a `TransientFor` handle.
pub const MAX_HANDLE: usize = 256;
pub const MAX_PAYLOAD: usize = 16 << 20;
/// Pixel bytes of one `Frame` event; larger damage is sent in stripes.
pub const MAX_FRAME_PIXELS: usize = 4 << 20;

#[derive(Clone, Copy, FromBytes, IntoBytes, KnownLayout, Immutable, Unaligned)]
#[repr(C)]
pub struct Header {
    pub length: U32,
    pub opcode: U32,
    pub id: U32,
}

pub const HEADER_LEN: usize = size_of::<Header>();

#[derive(Debug, Error, PartialEq, Eq)]
pub enum ProtocolError {
    #[error("frame payload exceeds {MAX_PAYLOAD} bytes")]
    Oversized,
    #[error("unknown opcode {0}")]
    UnknownOpcode(u32),
    #[error("malformed payload for opcode {0}")]
    Malformed(u32),
    #[error("unsupported protocol version {0}")]
    Version(u32),
    #[error("invalid field value for opcode {0}")]
    Invalid(u32),
}

type Result<T> = std::result::Result<T, ProtocolError>;

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub struct StoreId {
    pub persistent: bool,
    pub id: u64,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Decision {
    Cancel,
    Allow,
    Download,
    AllowWithoutAppLink,
}

impl Decision {
    pub fn allows(self) -> bool {
        matches!(self, Decision::Allow | Decision::AllowWithoutAppLink)
    }
}

bitflags! {
    /// Website data categories of `DW_STORE_CLEAR`.
    #[derive(Clone, Copy, Debug, PartialEq, Eq)]
    pub struct DataMask: u32 {
        const MEMORY_CACHE = 1 << 0;
        const DISK_CACHE = 1 << 1;
        const OFFLINE_CACHE = 1 << 2;
        const COOKIES = 1 << 3;
        const SESSION_STORAGE = 1 << 4;
        const LOCAL_STORAGE = 1 << 5;
        const INDEXED_DB = 1 << 6;
        const FETCH_CACHE = 1 << 7;
        const WEBSQL = 1 << 8;
        const SERVICE_WORKERS = 1 << 9;
    }
}

#[derive(Debug, PartialEq, Eq)]
pub struct Create {
    /// The X11 window to embed into; 0 gives the view a window of its own.
    pub parent: u32,
    pub width: u32,
    pub height: u32,
    pub store: StoreId,
}

#[derive(Debug, PartialEq, Eq)]
pub enum Command {
    Create(Create),
    LoadUri(String),
    LoadHtml { base: String, html: String },
    Decide(Decision),
    Resize { width: u32, height: u32 },
    Close,
    LoadRequest { uri: String, headers: Vec<(HeaderName, HeaderValue)> },
    ClientEvent(u32),
    StoreOpen(StoreId),
    StoreClear { mask: DataMask, since_us: u64 },
    ApplicationName(String),
    /// xdg-foreign handle of the client's toplevel; empty when it has none.
    TransientFor(String),
    /// Pointer position in view pixels from the top left.
    Pointer { x: i32, y: i32 },
    /// Cocoa button number, pressed.
    Button { button: u32, pressed: bool },
    PointerLeft,
    /// Deltas in thousandths, Cocoa signs: precise in pixels, otherwise in wheel notches.
    Scroll { precise: bool, dx: i32, dy: i32 },
    /// macOS virtual key code, pressed.
    Key { code: u32, pressed: bool },
    Focus(bool),
    /// Whether the page draws its default background; otherwise it is transparent.
    DrawsBackground(bool),
}

#[derive(FromBytes, KnownLayout, Immutable, Unaligned)]
#[repr(C)]
struct CreateWire {
    version: U32,
    parent: U32,
    width: U32,
    height: U32,
    persistent: U32,
    store: U64,
}

#[derive(FromBytes, KnownLayout, Immutable, Unaligned)]
#[repr(C)]
struct StoreOpenWire {
    version: U32,
    persistent: U32,
    store: U64,
}

#[derive(FromBytes, KnownLayout, Immutable, Unaligned)]
#[repr(C)]
struct StoreClearWire {
    mask: U32,
    since: U64,
}

#[derive(FromBytes, KnownLayout, Immutable, Unaligned)]
#[repr(C)]
struct SizeWire {
    width: U32,
    height: U32,
}

/// Reads length-prefixed fields from one payload.
struct Fields<'a> {
    opcode: u32,
    rest: &'a [u8],
}

impl<'a> Fields<'a> {
    fn u32(&mut self) -> Result<u32> {
        let (value, rest) = U32::read_from_prefix(self.rest).map_err(|_| self.malformed())?;
        self.rest = rest;
        Ok(value.get())
    }

    fn bytes(&mut self, length: u32) -> Result<&'a [u8]> {
        let (head, rest) = self.rest.split_at_checked(length as usize).ok_or(self.malformed())?;
        self.rest = rest;
        Ok(head)
    }

    fn text(&mut self, length: u32) -> Result<String> {
        let bytes = self.bytes(length)?;
        text(self.opcode, bytes)
    }

    fn finish(self) -> Result<()> {
        if self.rest.is_empty() { Ok(()) } else { Err(self.malformed()) }
    }

    fn malformed(&self) -> ProtocolError {
        ProtocolError::Malformed(self.opcode)
    }
}

fn text(opcode: u32, bytes: &[u8]) -> Result<String> {
    let text = std::str::from_utf8(bytes).map_err(|_| ProtocolError::Invalid(opcode))?;
    if text.contains('\0') {
        return Err(ProtocolError::Invalid(opcode));
    }
    Ok(text.to_owned())
}

fn fixed<T: FromBytes + KnownLayout + Immutable>(opcode: u32, payload: &[u8]) -> Result<&T> {
    T::ref_from_bytes(payload).map_err(|_| ProtocolError::Malformed(opcode))
}

fn flag(opcode: u32, value: u32) -> Result<bool> {
    match value {
        0 => Ok(false),
        1 => Ok(true),
        _ => Err(ProtocolError::Invalid(opcode)),
    }
}

fn version(value: u32) -> Result<()> {
    if value == VERSION { Ok(()) } else { Err(ProtocolError::Version(value)) }
}

pub fn decode(opcode: u32, payload: &[u8]) -> Result<Command> {
    let mut fields = Fields { opcode, rest: payload };
    let command = match opcode {
        1 => {
            let wire: &CreateWire = fixed(opcode, payload)?;
            version(wire.version.get())?;
            return Ok(Command::Create(Create {
                parent: wire.parent.get(),
                width: wire.width.get(),
                height: wire.height.get(),
                store: StoreId {
                    persistent: flag(opcode, wire.persistent.get())?,
                    id: wire.store.get(),
                },
            }));
        }
        2 => return Ok(Command::LoadUri(text(opcode, payload)?)),
        3 => {
            let length = fields.u32()?;
            let base = fields.text(length)?;
            let html = text(opcode, fields.rest)?;
            return Ok(Command::LoadHtml { base, html });
        }
        4 => {
            let decision = match fields.u32()? {
                0 => Decision::Cancel,
                1 => Decision::Allow,
                2 => Decision::Download,
                3 => Decision::AllowWithoutAppLink,
                _ => return Err(ProtocolError::Invalid(opcode)),
            };
            fields.finish()?;
            return Ok(Command::Decide(decision));
        }
        5 => {
            let size: &SizeWire = fixed(opcode, payload)?;
            return Ok(Command::Resize { width: size.width.get(), height: size.height.get() });
        }
        6 => Command::Close,
        7 => {
            let uri_length = fields.u32()?;
            let count = fields.u32()?;
            let uri = fields.text(uri_length)?;
            // Each header needs at least its two length fields.
            if count as usize > fields.rest.len() / 8 {
                return Err(fields.malformed());
            }
            let mut headers = Vec::with_capacity(count as usize);
            for _ in 0..count {
                let name_length = fields.u32()?;
                let value_length = fields.u32()?;
                let name = HeaderName::from_bytes(fields.bytes(name_length)?)
                    .map_err(|_| ProtocolError::Invalid(opcode))?;
                let value = HeaderValue::from_bytes(fields.bytes(value_length)?)
                    .map_err(|_| ProtocolError::Invalid(opcode))?;
                if value.to_str().is_err() {
                    return Err(ProtocolError::Invalid(opcode));
                }
                headers.push((name, value));
            }
            Command::LoadRequest { uri, headers }
        }
        8 => Command::ClientEvent(fields.u32()?),
        9 => {
            let wire: &StoreOpenWire = fixed(opcode, payload)?;
            version(wire.version.get())?;
            return Ok(Command::StoreOpen(StoreId {
                persistent: flag(opcode, wire.persistent.get())?,
                id: wire.store.get(),
            }));
        }
        10 => {
            let wire: &StoreClearWire = fixed(opcode, payload)?;
            let mask = DataMask::from_bits(wire.mask.get()).ok_or(ProtocolError::Invalid(opcode))?;
            return Ok(Command::StoreClear { mask, since_us: wire.since.get() });
        }
        11 => return Ok(Command::ApplicationName(text(opcode, payload)?)),
        12 if payload.len() > MAX_HANDLE => return Err(ProtocolError::Invalid(opcode)),
        12 => return Ok(Command::TransientFor(text(opcode, payload)?)),
        15 => {
            let x = fields.u32()? as i32;
            Command::Pointer { x, y: fields.u32()? as i32 }
        }
        16 => {
            let button = fields.u32()?;
            Command::Button { button, pressed: flag(opcode, fields.u32()?)? }
        }
        17 => Command::PointerLeft,
        18 => {
            let precise = flag(opcode, fields.u32()?)?;
            let dx = fields.u32()? as i32;
            Command::Scroll { precise, dx, dy: fields.u32()? as i32 }
        }
        19 => {
            let code = fields.u32()?;
            Command::Key { code, pressed: flag(opcode, fields.u32()?)? }
        }
        20 => Command::Focus(flag(opcode, fields.u32()?)?),
        21 => Command::DrawsBackground(flag(opcode, fields.u32()?)?),
        _ => return Err(ProtocolError::UnknownOpcode(opcode)),
    };
    fields.finish()?;
    Ok(command)
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(u32)]
pub enum ErrorKind {
    Other = 0,
    Network,
    Policy,
    Tls,
    Io,
    Cancelled,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(u32)]
pub enum ClearOutcome {
    Done = 0,
    Failed,
    UnsupportedRange,
}

/// Pointer shapes of `Event::Cursor`.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(u32)]
pub enum Cursor {
    Arrow = 0,
    PointingHand,
    IBeam,
    Crosshair,
    NotAllowed,
    OpenHand,
    ClosedHand,
    ResizeLeftRight,
    ResizeUpDown,
    Hidden,
}

pub const NAVIGATION_OTHER: u32 = u32::MAX;
pub const RESPONSE_MAIN: u32 = 1;
pub const RESPONSE_MIME_SUPPORTED: u32 = 2;
pub const UNKNOWN_LENGTH: u64 = u64::MAX;

#[derive(Debug)]
pub enum Event<'a> {
    Ready { child: u32 },
    Policy { navigation_type: u32, uri: &'a str, method: &'a str },
    LoadChanged(u32),
    LoadFailed { kind: ErrorKind, code: i32 },
    LoadProgress(u32),
    ResponsePolicy {
        flags: u32,
        status: u32,
        content_length: u64,
        uri: &'a str,
        mime: &'a str,
        headers: &'a [(String, String)],
    },
    UriChanged(&'a str),
    StoreCleared(ClearOutcome),
    /// A rectangle of the view's pixels, premultiplied BGRA rows, in a canvas of the given size.
    Frame { width: u32, height: u32, x: u32, y: u32, w: u32, h: u32, pixels: &'a [u8] },
    Cursor(Cursor),
}

impl Event<'_> {
    fn opcode(&self) -> u32 {
        match self {
            Event::Ready { .. } => 101,
            Event::Policy { .. } => 102,
            Event::LoadChanged(_) => 103,
            Event::LoadFailed { .. } => 104,
            Event::LoadProgress(_) => 105,
            Event::ResponsePolicy { .. } => 106,
            Event::UriChanged(_) => 107,
            Event::StoreCleared(_) => 108,
            Event::Frame { .. } => 109,
            Event::Cursor(_) => 110,
        }
    }

    /// Encodes a complete frame, refusing payloads the peer would reject.
    pub fn frame(&self, id: u32) -> Result<Vec<u8>> {
        let mut payload = Vec::new();
        match *self {
            Event::Ready { child } => payload.put_u32(child),
            Event::Policy { navigation_type, uri, method } => {
                payload.put_u32(navigation_type);
                put_length(&mut payload, uri)?;
                put_length(&mut payload, method)?;
                payload.put_slice(uri.as_bytes());
                payload.put_slice(method.as_bytes());
            }
            Event::LoadChanged(stage) => payload.put_u32(stage),
            Event::LoadFailed { kind, code } => {
                payload.put_u32(kind as u32);
                payload.put_i32(code);
            }
            Event::LoadProgress(millionths) => payload.put_u32(millionths),
            Event::ResponsePolicy { flags, status, content_length, uri, mime, headers } => {
                payload.put_u32(flags);
                payload.put_u32(status);
                payload.put_u64(content_length);
                put_length(&mut payload, uri)?;
                put_length(&mut payload, mime)?;
                payload.put_u32(u32::try_from(headers.len()).map_err(|_| ProtocolError::Oversized)?);
                payload.put_slice(uri.as_bytes());
                payload.put_slice(mime.as_bytes());
                for (name, value) in headers {
                    put_length(&mut payload, name)?;
                    put_length(&mut payload, value)?;
                    payload.put_slice(name.as_bytes());
                    payload.put_slice(value.as_bytes());
                }
            }
            Event::UriChanged(uri) => payload.put_slice(uri.as_bytes()),
            Event::StoreCleared(outcome) => payload.put_u32(outcome as u32),
            Event::Frame { width, height, x, y, w, h, pixels } => {
                if pixels.len() != w as usize * h as usize * 4 {
                    return Err(ProtocolError::Invalid(109));
                }
                payload.reserve(24 + pixels.len());
                for value in [width, height, x, y, w, h] {
                    payload.put_u32(value);
                }
                payload.put_slice(pixels);
            }
            Event::Cursor(cursor) => payload.put_u32(cursor as u32),
        }
        if payload.len() > MAX_PAYLOAD {
            return Err(ProtocolError::Oversized);
        }

        let header = Header {
            length: U32::new(payload.len() as u32),
            opcode: U32::new(self.opcode()),
            id: U32::new(id),
        };
        let mut frame = Vec::with_capacity(HEADER_LEN + payload.len());
        frame.put_slice(header.as_bytes());
        frame.put_slice(&payload);
        Ok(frame)
    }
}

fn put_length(payload: &mut Vec<u8>, field: &str) -> Result<()> {
    let length = u32::try_from(field.len()).map_err(|_| ProtocolError::Oversized)?;
    payload.put_u32(length);
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn be(values: &[u32]) -> Vec<u8> {
        values.iter().flat_map(|value| value.to_be_bytes()).collect()
    }

    #[test]
    fn decodes_create() {
        let mut payload = be(&[VERSION, 7, 600, 400, 0]);
        payload.extend(1u64.to_be_bytes());
        let expected = Create { parent: 7, width: 600, height: 400, store: StoreId { persistent: false, id: 1 } };
        assert_eq!(decode(1, &payload), Ok(Command::Create(expected)));
    }

    #[test]
    fn rejects_wrong_version_and_persistence() {
        let mut payload = be(&[8, 7, 600, 400, 0]);
        payload.extend(1u64.to_be_bytes());
        assert_eq!(decode(1, &payload), Err(ProtocolError::Version(8)));

        let mut lease = be(&[VERSION, u32::MAX]);
        lease.extend(0u64.to_be_bytes());
        assert_eq!(decode(9, &lease), Err(ProtocolError::Invalid(9)));
    }

    #[test]
    fn decodes_stage_commands() {
        assert_eq!(decode(12, b"handle"), Ok(Command::TransientFor("handle".into())));
        assert_eq!(decode(12, &[b'h'; MAX_HANDLE + 1]), Err(ProtocolError::Invalid(12)));
        assert_eq!(decode(15, &be(&[3, (-2i32) as u32])), Ok(Command::Pointer { x: 3, y: -2 }));
        assert_eq!(decode(16, &be(&[0, 2])), Err(ProtocolError::Invalid(16)));
        assert_eq!(decode(18, &be(&[0, 0, (-1000i32) as u32])), Ok(Command::Scroll { precise: false, dx: 0, dy: -1000 }));
        assert_eq!(decode(19, &be(&[0x24, 1])), Ok(Command::Key { code: 0x24, pressed: true }));
        assert_eq!(decode(20, &be(&[0, 0])), Err(ProtocolError::Malformed(20)));
        assert_eq!(decode(21, &be(&[0])), Ok(Command::DrawsBackground(false)));
        assert_eq!(decode(21, &be(&[2])), Err(ProtocolError::Invalid(21)));
        assert_eq!(decode(13, &be(&[1])), Err(ProtocolError::UnknownOpcode(13)));
    }

    #[test]
    fn rejects_short_html_base() {
        let mut payload = be(&[100]);
        payload.extend(b"short");
        assert_eq!(decode(3, &payload), Err(ProtocolError::Malformed(3)));
    }

    #[test]
    fn decodes_request_headers() {
        let mut payload = be(&[3, 1]);
        payload.extend(b"a:b");
        payload.extend(be(&[1, 2]));
        payload.extend(b"Xok");
        let Ok(Command::LoadRequest { uri, headers }) = decode(7, &payload) else { panic!() };
        assert_eq!(uri, "a:b");
        assert_eq!(headers[0].0.as_str(), "x");
        assert_eq!(headers[0].1, "ok");
    }

    #[test]
    fn rejects_header_injection() {
        let value = b"rejected\r\nInjected: value";
        let mut payload = be(&[3, 1]);
        payload.extend(b"a:b");
        payload.extend(be(&[1, value.len() as u32]));
        payload.extend(b"X");
        payload.extend(value);
        assert_eq!(decode(7, &payload), Err(ProtocolError::Invalid(7)));
    }

    #[test]
    fn rejects_unknown_clear_bits_and_trailing_bytes() {
        let mut clear = be(&[1 << 31]);
        clear.extend(0u64.to_be_bytes());
        assert_eq!(decode(10, &clear), Err(ProtocolError::Invalid(10)));
        assert_eq!(decode(6, &[0]), Err(ProtocolError::Malformed(6)));
        assert_eq!(decode(99, &[]), Err(ProtocolError::UnknownOpcode(99)));
    }

    #[test]
    fn encodes_policy_frame() {
        let frame = Event::Policy { navigation_type: NAVIGATION_OTHER, uri: "u", method: "GET" }.frame(5).unwrap();
        let mut expected = be(&[4 + 4 + 4 + 1 + 3, 102, 5, u32::MAX, 1, 3]);
        expected.extend(b"uGET");
        assert_eq!(frame, expected);
    }
}
