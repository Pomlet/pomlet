//! Web-process extension exposing WebAuthn to secure main documents.
//!
//! The UI process passes `passkey.js` as initialization data. Each secure
//! main document gets a fresh generation; the installed `native` function
//! tags requests with it so that replies never reach a later document.
//! Requests and replies are never logged.

mod native;

use std::cell::RefCell;
use std::collections::HashMap;

use glib::prelude::*;
use glib::translate::FromGlibPtrNone;
use javascriptcore6::Value;
use webkit_web_process_extension6::{Frame, ScriptWorld, UserMessage, WebPage, WebProcessExtension, ffi};

pub(crate) const REQUEST: &str = "pomlet.webauthn";
pub(crate) const CANCEL: &str = "pomlet.webauthn.cancel";
const CURRENT: &str = "pomlet.webauthn.current";

thread_local! {
    static GENERATIONS: RefCell<HashMap<u64, u64>> = RefCell::default();
}

pub(crate) fn is_current(page: u64, generation: u64) -> bool {
    GENERATIONS.with_borrow(|generations| generations.get(&page) == Some(&generation))
}

fn next_generation(page: u64) -> u64 {
    GENERATIONS.with_borrow_mut(|generations| {
        let generation = generations.entry(page).or_default();
        *generation += 1;
        *generation
    })
}

/// # Safety
/// Called once by WebKit with a valid extension and its user data.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn webkit_web_process_extension_initialize_with_user_data(
    extension: *mut ffi::WebKitWebProcessExtension,
    user_data: *const glib::ffi::GVariant,
) {
    let extension = unsafe { WebProcessExtension::from_glib_none(extension) };
    let script = unsafe { glib::Variant::from_glib_none(user_data) }.get::<String>();
    let (Some(script), Some(world)) = (script, ScriptWorld::default()) else { return };

    extension.connect_page_created(|_, page| {
        page.connect_user_message_received(|page, message| {
            if message.name().as_deref() != Some(CURRENT) {
                return false;
            }
            let generation = message.parameters().and_then(|value| value.get::<u64>());
            let current = generation.is_some_and(|generation| is_current(page.id(), generation));
            message.send_reply(&UserMessage::new(CURRENT, Some(&current.to_variant())));
            true
        });
    });
    world.connect_window_object_cleared(move |world, page, frame| install(&script, world, page, frame));
}

fn install(script: &str, world: &ScriptWorld, page: &WebPage, frame: &Frame) {
    if !frame.is_main_frame() {
        return;
    }
    // Requests of the previous document become stale even if this one is not secure.
    let generation = next_generation(page.id());
    let Some(origin) = frame.uri().as_deref().and_then(secure_origin) else { return };
    let Some(context) = frame.js_context_for_script_world(world) else { return };

    let secure = context.value("isSecureContext").is_some_and(|value| value.to_boolean());
    let document_origin = context.evaluate("location.origin").map(|value| value.to_str());
    if !secure || document_origin.as_deref() != Some(origin.as_str()) {
        return;
    }

    let Some(installer) = context.evaluate(script).filter(Value::is_function) else { return };
    let native = native::function(&context, page, origin, generation);
    let _ = installer.function_callv(&[native]);
    context.clear_exception();
}

/// Serializes an https origin the way the UI process does.
fn secure_origin(uri: &str) -> Option<String> {
    let uri = glib::Uri::parse(uri, glib::UriFlags::NONE).ok()?;
    if !uri.scheme().eq_ignore_ascii_case("https") {
        return None;
    }
    let host = uri.host()?.to_ascii_lowercase();
    match uri.port() {
        -1 | 443 => Some(format!("https://{host}")),
        port => Some(format!("https://{host}:{port}")),
    }
}

#[cfg(test)]
mod tests {
    use super::secure_origin;

    #[test]
    fn serializes_https_origins_only() {
        assert_eq!(secure_origin("https://Login.Pomlet.test/x").as_deref(), Some("https://login.pomlet.test"));
        assert_eq!(secure_origin("https://a.test:8443/").as_deref(), Some("https://a.test:8443"));
        assert_eq!(secure_origin("about:blank"), None);
    }
}
