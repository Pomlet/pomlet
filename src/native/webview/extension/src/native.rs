//! The `native(operation, json[, request])` function given to `passkey.js`.
//! The bindings lack variadic JavaScript functions, so it is
//! created through the C API.

use std::cell::Cell;
use std::ptr;

use glib::prelude::*;
use glib::translate::{FromGlibPtrFull, FromGlibPtrNone, IntoGlib, IntoGlibPtr, ToGlibPtr};
use javascriptcore6::{Context, Value, ffi as jsc};
use webkit_web_process_extension6::{UserMessage, WebPage};

use crate::{CANCEL, REQUEST, is_current};

struct Bridge {
    page: glib::WeakRef<WebPage>,
    page_id: u64,
    origin: String,
    generation: u64,
    requests: Cell<u32>,
}

pub fn function(context: &Context, page: &WebPage, origin: String, generation: u64) -> Value {
    let bridge = Box::new(Bridge { page: page.downgrade(), page_id: page.id(), origin, generation, requests: Cell::new(0) });
    let callback: unsafe extern "C" fn(*mut glib::ffi::GPtrArray, glib::ffi::gpointer) -> *mut jsc::JSCValue = call;
    // SAFETY: JSC invokes `call` with a JSCValue array and the bridge, expects
    // a new reference back and frees the bridge through `free`.
    unsafe {
        Value::from_glib_full(jsc::jsc_value_new_function_variadic(
            context.to_glib_none().0,
            c"native".as_ptr(),
            Some(std::mem::transmute::<
                unsafe extern "C" fn(*mut glib::ffi::GPtrArray, glib::ffi::gpointer) -> *mut jsc::JSCValue,
                unsafe extern "C" fn(),
            >(callback)),
            Box::into_raw(bridge).cast(),
            Some(free),
            Value::static_type().into_glib(),
        ))
    }
}

unsafe extern "C" fn free(bridge: glib::ffi::gpointer) {
    drop(unsafe { Box::from_raw(bridge.cast::<Bridge>()) });
}

unsafe extern "C" fn call(arguments: *mut glib::ffi::GPtrArray, bridge: glib::ffi::gpointer) -> *mut jsc::JSCValue {
    let bridge = unsafe { &*bridge.cast::<Bridge>() };
    let arguments = unsafe { &*arguments };
    let arguments: Vec<Value> = match arguments.len {
        0 => Vec::new(),
        length => unsafe { std::slice::from_raw_parts(arguments.pdata, length as usize) }
            .iter()
            .map(|&value| unsafe { Value::from_glib_none(value.cast::<jsc::JSCValue>()) })
            .collect(),
    };
    let Some(context) = Context::current() else { return ptr::null_mut() };
    bridge.call(&context, &arguments).into_glib_ptr()
}

impl Bridge {
    fn call(&self, context: &Context, arguments: &[Value]) -> Value {
        let text = |index: usize| arguments.get(index).filter(|value| value.is_string()).map(|value| value.to_str());
        let (Some(operation), Some(json), Some(page)) = (text(0), text(1), self.page.upgrade()) else {
            return Value::new_undefined(context);
        };

        if operation == "cancel" {
            let request = arguments.get(2).map_or(0.0, Value::to_double) as u32;
            let message = UserMessage::new(CANCEL, Some(&(request, self.generation).to_variant()));
            page.send_message_to_view(&message, None::<&gio::Cancellable>, |_| {});
            return Value::new_undefined(context);
        }

        let request = self.requests.get().wrapping_add(1).max(1);
        self.requests.set(request);
        let mut resolver = None;
        let promise = Value::new_promise(context, |resolve, _| resolver = Some(resolve.clone()));
        let parameters = (operation.as_str(), json.as_str(), self.origin.as_str(), request, self.generation);
        let message = UserMessage::new(REQUEST, Some(&parameters.to_variant()));
        let (page_id, generation) = (self.page_id, self.generation);
        page.send_message_to_view(&message, None::<&gio::Cancellable>, move |reply| {
            let (Some(resolve), true) = (resolver, is_current(page_id, generation)) else { return };
            let Some(context) = resolve.context() else { return };
            let reply = reply.ok().and_then(|reply| reply.parameters()).and_then(|value| value.get::<(bool, String, String)>());
            let (ok, error, json) = reply.unwrap_or_else(|| (false, "AbortError".into(), String::new()));
            let result = Value::from_json(&context, "{}");
            result.object_set_property("ok", &Value::new_boolean(&context, ok));
            result.object_set_property("error", &Value::new_string(&context, Some(&error)));
            result.object_set_property("json", &Value::new_string(&context, Some(&json)));
            let _ = resolve.function_callv(&[result]);
        });

        let handle = Value::from_json(context, "{}");
        handle.object_set_property("id", &Value::new_number(context, request.into()));
        handle.object_set_property("promise", &promise);
        handle
    }
}
