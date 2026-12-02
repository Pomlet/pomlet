//! Frames between Darling's libaks (src/libaks/client) and pomlet-keystore.
//! One request per connection; integers are big-endian u32.
//! Request: payload byte count, op, key class, payload. Response: payload byte count, status, payload.
//! Payloads are key material: never log them.
#![no_std]

/// The socket inside the Darling prefix. launchd starts secd, so it cannot be told another one.
pub const SOCKET: &str = "/private/var/run/pomlet/keystore.sock";
pub const MAX_PAYLOAD: usize = 4096;

/// Empty answer: unlocked, or STATUS_LOCKED.
pub const OP_STATE: u32 = 1;
/// RFC 3394 AES key wrap with the class's key; the key is at least 16 bytes, a multiple of 8.
pub const OP_WRAP: u32 = 2;
pub const OP_UNWRAP: u32 = 3;
/// The keybag's 16-byte UUID.
pub const OP_UUID: u32 = 4;

pub const STATUS_OK: u32 = 0;
pub const STATUS_LOCKED: u32 = 1;
pub const STATUS_DECODE: u32 = 2;
pub const STATUS_BAD_ARGUMENT: u32 = 3;
