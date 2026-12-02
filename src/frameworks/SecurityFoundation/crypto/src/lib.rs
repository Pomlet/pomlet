// AES-GCM for SecurityFoundation's SFAuthenticatedEncryptionOperation and
// random keys for SFAESKey, through CommonCrypto. Seals take a fresh random 96-bit IV and give a
// 128-bit tag; opens accept only full 128-bit tags and wipe the output when authentication fails.

use std::ffi::c_void;
use std::slice;

pub const OK: i32 = 0;
pub const BAD_ARGUMENT: i32 = 1;
pub const NOT_AUTHENTIC: i32 = 2;
pub const FAILED: i32 = 3;

pub const IV_LEN: usize = 12;
pub const TAG_LEN: usize = 16;

const ALGORITHM_AES: u32 = 0;
const SUCCESS: i32 = 0;
const PARAM_ERROR: i32 = -4300;

extern "C" {
    fn CCRandomGenerateBytes(bytes: *mut c_void, count: usize) -> i32;
    fn CCCryptorGCMOneshotEncrypt(algorithm: u32, key: *const c_void, key_len: usize, iv: *const c_void, iv_len: usize,
                                  aad: *const c_void, aad_len: usize, input: *const c_void, len: usize,
                                  output: *mut c_void, tag: *mut c_void, tag_len: usize) -> i32;
    fn CCCryptorGCMOneshotDecrypt(algorithm: u32, key: *const c_void, key_len: usize, iv: *const c_void, iv_len: usize,
                                  aad: *const c_void, aad_len: usize, input: *const c_void, len: usize,
                                  output: *mut c_void, tag: *const c_void, tag_len: usize) -> i32;
}

// A caller's buffer; NULL is allowed when it is empty.
unsafe fn bytes<'a>(data: *const u8, len: usize) -> &'a [u8] {
    if len == 0 {
        &[]
    } else {
        // SAFETY: the caller passes len readable bytes.
        unsafe { slice::from_raw_parts(data, len) }
    }
}

unsafe fn bytes_mut<'a>(data: *mut u8, len: usize) -> &'a mut [u8] {
    if len == 0 {
        &mut []
    } else {
        // SAFETY: the caller passes len writable bytes.
        unsafe { slice::from_raw_parts_mut(data, len) }
    }
}

fn random(out: &mut [u8]) -> i32 {
    // SAFETY: out is writable for its length.
    match unsafe { CCRandomGenerateBytes(out.as_mut_ptr().cast(), out.len()) } {
        SUCCESS => OK,
        _ => FAILED,
    }
}

fn valid_key(key: &[u8]) -> bool {
    matches!(key.len(), 16 | 24 | 32)
}

/// Fills out with len bytes from the system's cryptographic random generator.
///
/// # Safety
/// out is writable for len bytes, or len is 0.
#[no_mangle]
pub unsafe extern "C" fn pomlet_sf_random(out: *mut u8, len: usize) -> i32 {
    if out.is_null() && len != 0 {
        return BAD_ARGUMENT;
    }
    random(unsafe { bytes_mut(out, len) })
}

/// Encrypts len bytes of input into output (len bytes), authenticating aad as well, and writes the
/// IV (IV_LEN bytes) and tag (TAG_LEN bytes) it used.
///
/// # Safety
/// Every pointer covers its length; iv and tag cover IV_LEN and TAG_LEN bytes.
#[no_mangle]
pub unsafe extern "C" fn pomlet_sf_gcm_seal(key: *const u8, key_len: usize, aad: *const u8, aad_len: usize,
                                           input: *const u8, len: usize, output: *mut u8,
                                           iv: *mut u8, tag: *mut u8) -> i32 {
    if [key.is_null(), aad.is_null() && aad_len != 0, input.is_null() && len != 0, output.is_null() && len != 0,
        iv.is_null(), tag.is_null()].contains(&true) {
        return BAD_ARGUMENT;
    }

    let (key, aad, input) = unsafe { (bytes(key, key_len), bytes(aad, aad_len), bytes(input, len)) };
    let (output, iv, tag) = unsafe { (bytes_mut(output, len), bytes_mut(iv, IV_LEN), bytes_mut(tag, TAG_LEN)) };
    if !valid_key(key) {
        return BAD_ARGUMENT;
    }

    let status = random(iv);
    if status != OK {
        return status;
    }

    // SAFETY: every buffer is valid for the length passed with it.
    let status = unsafe {
        CCCryptorGCMOneshotEncrypt(ALGORITHM_AES, key.as_ptr().cast(), key.len(), iv.as_ptr().cast(), iv.len(),
                                   aad.as_ptr().cast(), aad.len(), input.as_ptr().cast(), input.len(),
                                   output.as_mut_ptr().cast(), tag.as_mut_ptr().cast(), tag.len())
    };
    if status != SUCCESS {
        output.fill(0);
        return FAILED;
    }
    OK
}

/// Decrypts len bytes of input into output (len bytes) if tag authenticates it and aad under the key
/// and IV. Otherwise returns NOT_AUTHENTIC and leaves output zeroed.
///
/// # Safety
/// Every pointer covers its length.
#[no_mangle]
pub unsafe extern "C" fn pomlet_sf_gcm_open(key: *const u8, key_len: usize, aad: *const u8, aad_len: usize,
                                           iv: *const u8, iv_len: usize, input: *const u8, len: usize,
                                           tag: *const u8, tag_len: usize, output: *mut u8) -> i32 {
    if [key.is_null(), aad.is_null() && aad_len != 0, iv.is_null(), input.is_null() && len != 0, tag.is_null(),
        output.is_null() && len != 0].contains(&true) {
        return BAD_ARGUMENT;
    }

    let (key, aad, iv) = unsafe { (bytes(key, key_len), bytes(aad, aad_len), bytes(iv, iv_len)) };
    let (input, tag, output) = unsafe { (bytes(input, len), bytes(tag, tag_len), bytes_mut(output, len)) };
    if !valid_key(key) || iv.is_empty() || tag.len() != TAG_LEN {
        return BAD_ARGUMENT;
    }

    // SAFETY: as in pomlet_sf_gcm_seal.
    let status = unsafe {
        CCCryptorGCMOneshotDecrypt(ALGORITHM_AES, key.as_ptr().cast(), key.len(), iv.as_ptr().cast(), iv.len(),
                                   aad.as_ptr().cast(), aad.len(), input.as_ptr().cast(), input.len(),
                                   output.as_mut_ptr().cast(), tag.as_ptr().cast(), tag.len())
    };
    // CommonCrypto documents only "an error" for a tag mismatch, and the arguments are valid here.
    if status != SUCCESS {
        output.fill(0);
        return if status == PARAM_ERROR { FAILED } else { NOT_AUTHENTIC };
    }
    OK
}
