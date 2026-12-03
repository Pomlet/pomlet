// The keybag secret in the Secret Service, through libsecret's synchronous
// password API. libsecret unlocks a locked collection itself, prompting the user.

use std::ffi::{c_char, c_int, c_void, CStr, CString};
use std::ptr;

use zeroize::Zeroizing;

#[repr(C)]
struct SchemaAttribute {
    name: *const c_char,
    kind: c_int,
}

#[repr(C)]
struct Schema {
    name: *const c_char,
    flags: c_int,
    attributes: [SchemaAttribute; 32],
    reserved: c_int,
    reserved_pointers: [*mut c_void; 7],
}

#[repr(C)]
struct GError {
    domain: u32,
    code: c_int,
    message: *mut c_char,
}

#[link(name = "secret-1")]
extern "C" {
    fn secret_password_lookup_sync(schema: *const Schema, cancellable: *mut c_void, error: *mut *mut GError, ...) -> *mut c_char;
    fn secret_password_store_sync(schema: *const Schema, collection: *const c_char, label: *const c_char,
                                  password: *const c_char, cancellable: *mut c_void, error: *mut *mut GError, ...) -> c_int;
    fn secret_password_clear_sync(schema: *const Schema, cancellable: *mut c_void, error: *mut *mut GError, ...) -> c_int;
    fn secret_password_free(password: *mut c_char);
}

#[link(name = "glib-2.0")]
extern "C" {
    fn g_error_free(error: *mut GError);
}

// Stored keys are found by this schema, so it keeps the project's former name.
const SCHEMA_NAME: &CStr = c"org.darlinghq.Oriel.Keybag";
const ATTRIBUTE: &CStr = c"keybag";

fn schema() -> Schema {
    const NONE: SchemaAttribute = SchemaAttribute { name: ptr::null(), kind: 0 };
    let mut attributes = [NONE; 32];
    // SECRET_SCHEMA_ATTRIBUTE_STRING
    attributes[0] = SchemaAttribute { name: ATTRIBUTE.as_ptr(), kind: 0 };
    // SECRET_SCHEMA_NONE: lookups also match the xdg:schema attribute
    Schema { name: SCHEMA_NAME.as_ptr(), flags: 0, attributes, reserved: 0, reserved_pointers: [ptr::null_mut(); 7] }
}

// Takes a GError, returning its message without the secret.
fn take_error(error: *mut GError) -> String {
    if error.is_null() {
        return "the Secret Service failed".into();
    }
    // SAFETY: a GError set by libsecret has a NUL-terminated message.
    let message = unsafe { CStr::from_ptr((*error).message) }.to_string_lossy().into_owned();
    // SAFETY: the error is owned here.
    unsafe { g_error_free(error) };
    message
}

fn c_string(text: &str) -> Result<CString, String> {
    CString::new(text).map_err(|_| "NUL in a Secret Service string".to_string())
}

// The stored secret, None if there is none, or the error that kept the Secret Service from answering.
pub fn lookup(keybag: &str) -> Result<Option<Zeroizing<String>>, String> {
    let schema = schema();
    let keybag = c_string(keybag)?;
    let mut error = ptr::null_mut();
    // SAFETY: the attribute list is NULL-terminated and matches the schema.
    let password = unsafe {
        secret_password_lookup_sync(&schema, ptr::null_mut(), &mut error, ATTRIBUTE.as_ptr(), keybag.as_ptr(), ptr::null::<c_char>())
    };
    if !error.is_null() {
        return Err(take_error(error));
    }
    if password.is_null() {
        return Ok(None);
    }
    // SAFETY: libsecret returns a NUL-terminated string that secret_password_free clears and frees.
    let text = Zeroizing::new(unsafe { CStr::from_ptr(password) }.to_string_lossy().into_owned());
    unsafe { secret_password_free(password) };
    Ok(Some(text))
}

pub fn store(keybag: &str, secret: &str) -> Result<(), String> {
    let schema = schema();
    let label = c_string(&format!("Pomlet keychain key ({keybag})"))?;
    let keybag = c_string(keybag)?;
    let secret = Zeroizing::new(c_string(secret)?.into_bytes_with_nul());
    let mut error = ptr::null_mut();
    // SAFETY: as in lookup; libsecret copies the password.
    let stored = unsafe {
        secret_password_store_sync(&schema, c"default".as_ptr(), label.as_ptr(), secret.as_ptr().cast(), ptr::null_mut(), &mut error,
                                   ATTRIBUTE.as_ptr(), keybag.as_ptr(), ptr::null::<c_char>())
    };
    if stored == 0 {
        return Err(take_error(error));
    }
    Ok(())
}

pub fn clear(keybag: &str) -> Result<(), String> {
    let schema = schema();
    let keybag = c_string(keybag)?;
    let mut error = ptr::null_mut();
    // SAFETY: as in lookup. FALSE without an error means nothing matched.
    unsafe {
        secret_password_clear_sync(&schema, ptr::null_mut(), &mut error, ATTRIBUTE.as_ptr(), keybag.as_ptr(), ptr::null::<c_char>());
    }
    if !error.is_null() {
        return Err(take_error(error));
    }
    Ok(())
}
