//! The device keybag of Darling's AppleKeyStore. pomlet-keystore on the host
//! (src/native/keystore) wraps item keys with class keys that never enter Darling; while it cannot be
//! reached the keybag reads as locked. The C declarations are in ../include/libaks.h.

use std::ffi::c_int;
use std::io::{self, Read, Write};
use std::os::unix::net::UnixStream;
use std::sync::atomic::{compiler_fence, Ordering};
use std::time::Duration;

use pomlet_keystore_protocol as protocol;

type KernReturn = c_int;
type KeybagHandle = i32;

// kAKSReturn* in libaks.h; libaks.c checks that they match.
const SUCCESS: KernReturn = 0;
const ERROR: KernReturn = 5;
const NO_PERMISSION: KernReturn = 7;
const BAD_ARGUMENT: KernReturn = 10;
const NOT_FOUND: KernReturn = 12;
const DECODE_ERROR: KernReturn = 13;

const DEVICE_KEYBAG: KeybagHandle = 0;
const STATE_LOCKED: u32 = 1;
const STATE_BEEN_UNLOCKED: u32 = 4;
const GENERATION_NOOP: c_int = 0;
const MAX_KEY_LEN: usize = 512;
const MAX_WRAPPED_KEY_LEN: usize = MAX_KEY_LEN + 8;

// Unlocking the host keyring can wait for the user to type a password.
const TIMEOUT: Duration = Duration::from_secs(30);

fn wipe(bytes: &mut [u8]) {
    for byte in bytes.iter_mut() {
        // SAFETY: a valid, exclusive reference; volatile so the clearing is not optimised away.
        unsafe { std::ptr::write_volatile(byte, 0) };
    }
    compiler_fence(Ordering::SeqCst);
}

fn exchange(op: u32, class: u32, payload: &[u8]) -> io::Result<(u32, Vec<u8>)> {
    let mut stream = UnixStream::connect(protocol::SOCKET)?;
    stream.set_read_timeout(Some(TIMEOUT))?;
    stream.set_write_timeout(Some(TIMEOUT))?;

    let mut request = Vec::with_capacity(12 + payload.len());
    for word in [payload.len() as u32, op, class] {
        request.extend_from_slice(&word.to_be_bytes());
    }
    request.extend_from_slice(payload);
    let sent = stream.write_all(&request);
    wipe(&mut request);
    sent?;

    let mut header = [0u8; 8];
    stream.read_exact(&mut header)?;
    let [l0, l1, l2, l3, s0, s1, s2, s3] = header;
    let length = u32::from_be_bytes([l0, l1, l2, l3]) as usize;
    if length > protocol::MAX_PAYLOAD {
        return Err(io::ErrorKind::InvalidData.into());
    }
    let mut reply = vec![0; length];
    stream.read_exact(&mut reply)?;
    Ok((u32::from_be_bytes([s0, s1, s2, s3]), reply))
}

// One request to the keystore; the answer's payload on success.
fn call(op: u32, class: u32, payload: &[u8]) -> Result<Vec<u8>, KernReturn> {
    match exchange(op, class, payload) {
        Ok((protocol::STATUS_OK, reply)) => Ok(reply),
        Ok((protocol::STATUS_LOCKED, _)) | Err(_) => Err(NO_PERMISSION),
        Ok((protocol::STATUS_DECODE, _)) => Err(DECODE_ERROR),
        Ok(_) => Err(BAD_ARGUMENT),
    }
}

fn unlocked() -> KernReturn {
    call(protocol::OP_STATE, 0, &[]).map_or_else(|error| error, |_| SUCCESS)
}

/// # Safety
/// `state` is null or valid for a write.
#[no_mangle]
pub unsafe extern "C" fn aks_get_lock_state(handle: KeybagHandle, state: *mut u32) -> KernReturn {
    if handle != DEVICE_KEYBAG {
        return BAD_ARGUMENT;
    }

    let current = if unlocked() == SUCCESS { STATE_BEEN_UNLOCKED } else { STATE_LOCKED };
    if let Some(state) = state.as_mut() {
        *state = current;
    }
    SUCCESS
}

/// The host keybag stays unlocked while it can be reached, so an assertion only checks that it can.
#[no_mangle]
pub extern "C" fn aks_assert_hold(handle: KeybagHandle, _kind: i32, _timeout: u64) -> KernReturn {
    if handle != DEVICE_KEYBAG {
        return BAD_ARGUMENT;
    }
    unlocked()
}

#[no_mangle]
pub extern "C" fn aks_assert_drop(handle: KeybagHandle, _kind: i32) -> KernReturn {
    if handle != DEVICE_KEYBAG {
        return BAD_ARGUMENT;
    }
    SUCCESS
}

/// Class keys are never rolled: the generation stays 0 and no change is in progress.
///
/// # Safety
/// `current` is null or valid for a write.
#[no_mangle]
pub unsafe extern "C" fn aks_generation(handle: KeybagHandle, option: c_int, current: *mut u32) -> KernReturn {
    if handle != DEVICE_KEYBAG || option != GENERATION_NOOP {
        return BAD_ARGUMENT;
    }

    if let Some(current) = current.as_mut() {
        *current = 0;
    }
    SUCCESS
}

/// # Safety
/// `uuid` is valid for 16 bytes of writes.
#[no_mangle]
pub unsafe extern "C" fn aks_get_bag_uuid(handle: KeybagHandle, uuid: *mut u8) -> KernReturn {
    if handle != DEVICE_KEYBAG {
        return NOT_FOUND;
    }

    match call(protocol::OP_UUID, 0, &[]) {
        Ok(reply) if reply.len() == 16 => {
            std::ptr::copy_nonoverlapping(reply.as_ptr(), uuid, 16);
            SUCCESS
        }
        Ok(_) => ERROR,
        Err(error) => error,
    }
}

unsafe fn crypt(op: u32, source: *const u8, length: u32, class: c_int, keybag: KeybagHandle, data: *mut u8,
                dest_len: *mut c_int, max_length: usize) -> KernReturn {
    if keybag != DEVICE_KEYBAG || source.is_null() || data.is_null() || length as usize > max_length {
        return BAD_ARGUMENT;
    }
    let Some(capacity) = dest_len.as_mut() else {
        return BAD_ARGUMENT;
    };

    let input = std::slice::from_raw_parts(source, length as usize);
    let mut output = match call(op, class as u32, input) {
        Ok(output) => output,
        Err(error) => return error,
    };
    let result = match usize::try_from(*capacity) {
        Ok(room) if output.len() <= room => {
            std::ptr::copy_nonoverlapping(output.as_ptr(), data, output.len());
            *capacity = output.len() as c_int;
            SUCCESS
        }
        _ => BAD_ARGUMENT,
    };
    wipe(&mut output);
    result
}

/// # Safety
/// `source` is valid for `length` bytes, `data` for `*dest_len` bytes of writes, and `actual_class`
/// is null or valid for a write.
#[no_mangle]
pub unsafe extern "C" fn aks_wrap_key(source: *const u8, length: u32, class: c_int, keybag: KeybagHandle, data: *mut u8,
                                      dest_len: *mut c_int, actual_class: *mut c_int) -> KernReturn {
    let result = crypt(protocol::OP_WRAP, source, length, class, keybag, data, dest_len, MAX_KEY_LEN);
    if result == SUCCESS {
        if let Some(actual_class) = actual_class.as_mut() {
            *actual_class = class;
        }
    }
    result
}

/// # Safety
/// `source` is valid for `length` bytes and `data` for `*dest_len` bytes of writes.
#[no_mangle]
pub unsafe extern "C" fn aks_unwrap_key(source: *const u8, length: u32, class: c_int, keybag: KeybagHandle, data: *mut u8,
                                        dest_len: *mut c_int) -> KernReturn {
    crypt(protocol::OP_UNWRAP, source, length, class, keybag, data, dest_len, MAX_WRAPPED_KEY_LEN)
}
