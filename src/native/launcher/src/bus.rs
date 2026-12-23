//! Relays Darling programs to the desktop's session bus.
//!
//! In the rootless mode Darling maps this user to root in its user namespace, so the host libdbus
//! that Darling programs use claims uid 0 when it authenticates with EXTERNAL, and the desktop's bus,
//! which sees this user's uid on the socket, rejects it. The relay claims this user's uid instead,
//! declines file descriptor passing, which it does not carry, and then copies the bytes both ways.
//! Only programs that reach its socket, in a directory private to this user, connect through it.

use std::io::{self, BufRead, BufReader, Write};
use std::net::Shutdown;
use std::os::linux::net::SocketAddrExt;
use std::os::unix::net::{SocketAddr, UnixListener, UnixStream};
use std::thread;

/// Where a D-Bus address says the bus listens: the first `unix:path=` or `unix:abstract=` entry.
#[derive(Clone, Debug, PartialEq)]
pub enum Address {
    Path(String),
    Abstract(String),
}

impl Address {
    pub fn parse(address: &str) -> Option<Address> {
        address.split(';').find_map(|entry| {
            let options = entry.strip_prefix("unix:")?;
            options.split(',').find_map(|option| {
                let (key, value) = option.split_once('=')?;
                match key {
                    "path" => Some(Address::Path(unescape(value)?)),
                    "abstract" => Some(Address::Abstract(unescape(value)?)),
                    _ => None,
                }
            })
        })
    }

    fn connect(&self) -> io::Result<UnixStream> {
        match self {
            Address::Path(path) => UnixStream::connect(path),
            Address::Abstract(name) => UnixStream::connect_addr(&SocketAddr::from_abstract_name(name.as_bytes())?),
        }
    }
}

fn unescape(value: &str) -> Option<String> {
    let bytes = value.as_bytes();
    let mut out = Vec::with_capacity(bytes.len());
    let mut i = 0;
    while i < bytes.len() {
        if bytes[i] == b'%' {
            out.push(u8::from_str_radix(value.get(i + 1..i + 3)?, 16).ok()?);
            i += 3;
        } else {
            out.push(bytes[i]);
            i += 1;
        }
    }
    String::from_utf8(out).ok()
}

/// A D-Bus address of a socket path, escaped as the specification asks.
pub fn path_address(path: &str) -> String {
    let mut address = String::from("unix:path=");
    for byte in path.bytes() {
        if byte.is_ascii_alphanumeric() || b"-_/.\\*".contains(&byte) {
            address.push(byte as char);
        } else {
            address.push_str(&format!("%{byte:02x}"));
        }
    }
    address
}

/// Serves the listener on a thread of its own until the process exits.
pub fn serve(listener: UnixListener, desktop: Address) {
    thread::spawn(move || {
        for client in listener.incoming().flatten() {
            let desktop = desktop.clone();
            thread::spawn(move || {
                let _ = relay(client, &desktop);
            });
        }
    });
}

fn hex(text: &str) -> String {
    text.bytes().map(|byte| format!("{byte:02x}")).collect()
}

/// The client's authentication line as the desktop's bus is to see it, or None for one the relay
/// answers itself.
fn rewrite(line: &[u8], identity: &str, external: &mut bool) -> Option<Vec<u8>> {
    let text = line.strip_suffix(b"\r\n").unwrap_or(line);
    if text.starts_with(b"NEGOTIATE_UNIX_FD") {
        return None;
    }
    if text == b"AUTH EXTERNAL" || text.starts_with(b"AUTH EXTERNAL ") {
        *external = true;
        return Some(format!("AUTH EXTERNAL {identity}\r\n").into_bytes());
    }
    if text.starts_with(b"AUTH") {
        *external = false;
    } else if *external && (text == b"DATA" || text.starts_with(b"DATA ")) {
        return Some(format!("DATA {identity}\r\n").into_bytes());
    }
    Some(line.to_vec())
}

fn relay(client: UnixStream, desktop: &Address) -> io::Result<()> {
    let server = desktop.connect()?;
    let identity = hex(&rustix::process::getuid().as_raw().to_string());
    let mut from_client = BufReader::new(client.try_clone()?);
    let mut from_server = BufReader::new(server.try_clone()?);
    let mut to_client = client.try_clone()?;
    let mut to_server = server.try_clone()?;

    // The protocol starts with one byte that carries the credentials, then lines until BEGIN; the
    // server answers each line but BEGIN with one line.
    let mut first = Vec::new();
    from_client.read_until(b'\0', &mut first)?;
    if first != b"\0" {
        return Ok(());
    }
    to_server.write_all(b"\0")?;
    let mut external = false;
    loop {
        let mut line = Vec::new();
        if from_client.read_until(b'\n', &mut line)? == 0 {
            return Ok(());
        }
        let Some(line) = rewrite(&line, &identity, &mut external) else {
            to_client.write_all(b"ERROR\r\n")?;
            continue;
        };
        to_server.write_all(&line)?;
        if line == b"BEGIN\r\n" {
            break;
        }
        let mut reply = Vec::new();
        if from_server.read_until(b'\n', &mut reply)? == 0 {
            return Ok(());
        }
        to_client.write_all(&reply)?;
    }

    // What either side sent right behind the handshake is already in the buffers.
    to_server.write_all(from_client.buffer())?;
    to_client.write_all(from_server.buffer())?;
    let upstream = thread::spawn(move || {
        let _ = io::copy(&mut client.try_clone()?, &mut to_server);
        let _ = to_server.shutdown(Shutdown::Write);
        io::Result::Ok(())
    });
    let _ = io::copy(&mut from_server.into_inner(), &mut to_client);
    let _ = to_client.shutdown(Shutdown::Both);
    let _ = upstream.join();
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn addresses() {
        assert_eq!(Address::parse("unix:path=/run/user/1000/bus"), Some(Address::Path("/run/user/1000/bus".into())));
        assert_eq!(Address::parse("unix:guid=ab,abstract=/tmp/dbus-x"), Some(Address::Abstract("/tmp/dbus-x".into())));
        assert_eq!(Address::parse("tcp:host=h,port=1;unix:path=/a%20b"), Some(Address::Path("/a b".into())));
        assert_eq!(Address::parse("unixexec:path=/bin/sh"), None);
        assert_eq!(path_address("/p q/bus"), "unix:path=/p%20q/bus");
    }

    #[test]
    fn authentication_claims_this_user() {
        let mut external = false;
        assert_eq!(rewrite(b"AUTH EXTERNAL 30\r\n", "31303030", &mut external).unwrap(), b"AUTH EXTERNAL 31303030\r\n");
        assert_eq!(rewrite(b"DATA\r\n", "31303030", &mut external).unwrap(), b"DATA 31303030\r\n");
        assert_eq!(rewrite(b"NEGOTIATE_UNIX_FD\r\n", "31303030", &mut external), None);
        assert_eq!(rewrite(b"AUTH ANONYMOUS\r\n", "31303030", &mut external).unwrap(), b"AUTH ANONYMOUS\r\n");
        assert_eq!(rewrite(b"DATA 6869\r\n", "31303030", &mut external).unwrap(), b"DATA 6869\r\n");
        assert_eq!(rewrite(b"BEGIN\r\n", "31303030", &mut external).unwrap(), b"BEGIN\r\n");
    }
}
