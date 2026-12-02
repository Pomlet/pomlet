//! Client for `org.freedesktop.portal.experimental.Credential`.
//! Requests, results and errors are never logged.

use std::collections::HashMap;

use std::pin::Pin;

use futures_util::{FutureExt, Stream, StreamExt, select};
use gio::prelude::*;
use serde::Serialize;

const DESTINATION: &str = "org.freedesktop.portal.Desktop";
const PATH: &str = "/org/freedesktop/portal/desktop";
const CREDENTIAL: &str = "org.freedesktop.portal.experimental.Credential";
const REQUEST: &str = "org.freedesktop.portal.Request";
const CALL_TIMEOUT_MS: i32 = 25_000;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Operation {
    Get,
    Create,
}

/// DOMException names reported to the page.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Failure {
    Abort,
    Data,
    NotAllowed,
    NotSupported,
    Security,
    Unknown,
}

impl Failure {
    pub fn name(self) -> &'static str {
        match self {
            Failure::Abort => "AbortError",
            Failure::Data => "DataError",
            Failure::NotAllowed => "NotAllowedError",
            Failure::NotSupported => "NotSupportedError",
            Failure::Security => "SecurityError",
            Failure::Unknown => "UnknownError",
        }
    }
}

pub async fn connect() -> Result<gio::DBusConnection, glib::Error> {
    match std::env::var("POMLET_WEBVIEW_CREDENTIAL_BUS_ADDRESS") {
        Ok(address) => {
            let flags = gio::DBusConnectionFlags::AUTHENTICATION_CLIENT
                | gio::DBusConnectionFlags::MESSAGE_BUS_CONNECTION;
            gio::DBusConnection::for_address_future(&address, flags, None).await
        }
        Err(_) => gio::bus_get_future(gio::BusType::Session).await,
    }
}

#[derive(Debug, Default, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct Capabilities {
    pub hybrid_transport: bool,
    pub passkey_platform_authenticator: bool,
    pub user_verifying_platform_authenticator: bool,
}

/// A missing portal or provider reports nothing as available.
pub async fn capabilities(bus: &gio::DBusConnection) -> Capabilities {
    let reply = bus
        .call_future(
            Some(DESTINATION),
            PATH,
            "org.freedesktop.DBus.Properties",
            "GetAll",
            Some(&(CREDENTIAL,).to_variant()),
            Some(glib::VariantTy::new("(a{sv})").expect("valid type")),
            gio::DBusCallFlags::NONE,
            CALL_TIMEOUT_MS,
        )
        .await;
    let Some((properties,)) = reply.ok().and_then(|reply| reply.get::<(HashMap<String, glib::Variant>,)>()) else {
        return Capabilities::default();
    };
    let flag = |name: &str| properties.get(name).and_then(glib::Variant::get::<bool>).unwrap_or(false);
    Capabilities {
        hybrid_transport: flag("HybridTransport"),
        passkey_platform_authenticator: flag("PasskeyPlatformAuthenticator"),
        user_verifying_platform_authenticator: flag("UserVerifyingPlatformAuthenticator"),
    }
}

type Responses = Pin<Box<dyn Stream<Item = Result<(u32, glib::VariantDict), glib::variant::VariantTypeMismatchError>>>>;

/// The stream unsubscribes when dropped.
fn responses(bus: &gio::DBusConnection, path: &str) -> Responses {
    Box::pin(bus.receive_signal_parameters(Some(DESTINATION), Some(REQUEST), Some("Response"), Some(path), None, gio::DBusSignalFlags::NONE))
}

pub struct Ceremony<'a> {
    pub operation: Operation,
    pub parent_window: &'a str,
    pub origin: &'a str,
    pub request_json: &'a str,
    pub token: &'a str,
}

impl Ceremony<'_> {
    fn arguments(&self) -> glib::Variant {
        let options = glib::VariantDict::new(None);
        options.insert("handle_token", self.token);
        let mut arguments = vec![self.parent_window.to_variant(), self.origin.to_variant()];
        match self.operation {
            Operation::Get => {
                let public_key = glib::VariantDict::new(None);
                public_key.insert("request_json", self.request_json);
                options.insert_value("public_key", &public_key.end());
            }
            Operation::Create => {
                arguments.push("publicKey".to_variant());
                options.insert("public_key", self.request_json);
            }
        }
        arguments.push(options.end());
        glib::Variant::tuple_from_iter(arguments)
    }

    /// Runs the portal request; cancellation closes the submitted request.
    pub async fn run(&self, bus: &gio::DBusConnection, cancellable: &gio::Cancellable) -> Result<String, Failure> {
        let sender = bus.unique_name().ok_or(Failure::NotSupported)?;
        let sender = sender.trim_start_matches(':').replace('.', "_");
        let mut path = format!("{PATH}/request/{sender}/{}", self.token);
        // Portals may answer before the method reply; subscribe first.
        let mut responses = responses(bus, &path);

        let method = match self.operation {
            Operation::Get => "GetCredential",
            Operation::Create => "CreateCredential",
        };
        let reply = bus
            .call_future(
                Some(DESTINATION),
                PATH,
                CREDENTIAL,
                method,
                Some(&self.arguments()),
                Some(glib::VariantTy::new("(o)").expect("valid type")),
                gio::DBusCallFlags::NONE,
                CALL_TIMEOUT_MS,
            )
            .await
            .map_err(|_| Failure::NotSupported)?;
        let (handle,) = reply.get::<(glib::variant::ObjectPath,)>().ok_or(Failure::NotSupported)?;
        if handle.as_str() != path {
            path = handle.as_str().to_owned();
            responses = self::responses(bus, &path);
        }

        let response = select! {
            response = responses.next().fuse() => response,
            _ = cancellable.future().fuse() => None,
        };
        drop(responses);
        let Some(Ok((code, results))) = response else {
            close(bus, &path).await;
            return Err(Failure::Abort);
        };
        self.result(code, &results)
    }

    fn result(&self, code: u32, results: &glib::VariantDict) -> Result<String, Failure> {
        match code {
            0 => {}
            1 => return Err(Failure::NotAllowed),
            _ => return Err(Failure::Unknown),
        }
        let key = match self.operation {
            Operation::Get => "authentication_response_json",
            Operation::Create => "registration_response_json",
        };
        let json: String = results.lookup(key).ok().flatten().ok_or(Failure::Data)?;
        match serde_json::from_str::<serde_json::Value>(&json) {
            Ok(serde_json::Value::Object(_)) => Ok(json),
            _ => Err(Failure::Data),
        }
    }
}

async fn close(bus: &gio::DBusConnection, path: &str) {
    let _ = bus
        .call_future(Some(DESTINATION), path, REQUEST, "Close", None, None, gio::DBusCallFlags::NONE, CALL_TIMEOUT_MS)
        .await;
}

#[cfg(test)]
mod tests {
    use super::*;

    fn ceremony(operation: Operation) -> Ceremony<'static> {
        Ceremony { operation, parent_window: "x11:1", origin: "https://a.test", request_json: "{}", token: "t1" }
    }

    #[test]
    fn builds_portal_arguments() {
        assert_eq!(ceremony(Operation::Get).arguments().type_().as_str(), "(ssa{sv})");
        assert_eq!(ceremony(Operation::Create).arguments().type_().as_str(), "(sssa{sv})");
    }

    #[test]
    fn validates_results() {
        let results = glib::VariantDict::new(None);
        let get = ceremony(Operation::Get);
        assert_eq!(get.result(0, &results), Err(Failure::Data));
        results.insert("authentication_response_json", "not-json");
        assert_eq!(get.result(0, &results), Err(Failure::Data));
        results.insert("authentication_response_json", "{\"id\":\"x\"}");
        assert_eq!(get.result(0, &results).as_deref(), Ok("{\"id\":\"x\"}"));
        assert_eq!(get.result(1, &results), Err(Failure::NotAllowed));
    }
}
