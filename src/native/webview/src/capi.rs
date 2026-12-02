//! C interface of `passkey-portal.h`, used by the bridge fixture.

use std::ffi::{CStr, c_char};

use glib::translate::{FromGlibPtrBorrow, FromGlibPtrNone};
use webkit6::{UserMessage, WebView, ffi};

use crate::passkeys::Passkeys;

pub struct PomletPasskeyPortal(Passkeys);

/// # Safety
/// `view` must be a valid `WebKitWebView`; `parent_window` a valid C string.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn pomlet_passkey_portal_new(
    view: *mut ffi::WebKitWebView,
    parent_window: *const c_char,
) -> *mut PomletPasskeyPortal {
    let view: WebView = unsafe { WebView::from_glib_none(view) };
    let parent_window = unsafe { CStr::from_ptr(parent_window) }.to_string_lossy();
    Box::into_raw(Box::new(PomletPasskeyPortal(Passkeys::new(&view, &parent_window))))
}

/// # Safety
/// `portal` must come from `pomlet_passkey_portal_new`; `parent_window` must be a valid C string.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn pomlet_passkey_portal_set_parent(portal: *mut PomletPasskeyPortal, parent_window: *const c_char) {
    let parent_window = unsafe { CStr::from_ptr(parent_window) }.to_string_lossy();
    unsafe { &*portal }.0.set_parent(&parent_window);
}

/// # Safety
/// `portal` must come from `pomlet_passkey_portal_new`; `message` must be valid.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn pomlet_passkey_portal_message(
    portal: *mut PomletPasskeyPortal,
    message: *mut ffi::WebKitUserMessage,
) -> glib::ffi::gboolean {
    let portal = unsafe { &*portal };
    let message = unsafe { UserMessage::from_glib_borrow(message) };
    portal.0.message(&message).into()
}

/// # Safety
/// `portal` must come from `pomlet_passkey_portal_new`.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn pomlet_passkey_portal_cancel(portal: *mut PomletPasskeyPortal) {
    unsafe { &*portal }.0.cancel();
}

/// # Safety
/// `portal` must come from `pomlet_passkey_portal_new` and is invalid afterwards.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn pomlet_passkey_portal_free(portal: *mut PomletPasskeyPortal) {
    let portal = unsafe { Box::from_raw(portal) };
    portal.0.cancel();
}
