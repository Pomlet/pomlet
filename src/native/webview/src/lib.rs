//! Native WebKitGTK views embedded into Darling windows.
//!
//! Without arguments the helper serves one client on the connected socket
//! inherited as fd 3. With `--serve DATA` it accepts clients on the listening
//! socket inherited as fd 3 and holds the profile lock inherited as fd 4.

pub mod capi;
mod connection;
mod diagnostics;
mod keymap;
mod passkeys;
mod probe;
mod protocol;
mod session;
mod signals;
mod stage;
mod store;
mod view;
mod x11;

use std::ffi::OsString;
use std::io::Write;
use std::os::fd::{AsFd, BorrowedFd, FromRawFd, OwnedFd, RawFd};
use std::path::PathBuf;
use std::process::ExitCode;
use std::rc::Rc;

use gio::prelude::*;
use signal_hook::consts::{SIGINT, SIGTERM, SIGUSR2, SIGWINCH};

use session::Host;

const READY: &str = "NATIVE_WEBVIEW_ENGINE_READY\n";
const SOCKET_FD: RawFd = 3;
const LOCK_FD: RawFd = 4;

enum Mode {
    CheckRuntime,
    Serve(PathBuf),
    Fixture,
}

fn mode() -> Option<Mode> {
    let arguments: Vec<OsString> = std::env::args_os().skip(1).collect();
    match arguments.as_slice() {
        [] => Some(Mode::Fixture),
        [flag] if flag == "--check-runtime" => Some(Mode::CheckRuntime),
        [flag, data] if flag == "--serve" => Some(Mode::Serve(data.into())),
        _ => None,
    }
}

pub fn main() -> ExitCode {
    let Some(mode) = mode() else {
        eprintln!("usage: darling-native-webview [--check-runtime | --serve DATA]");
        return ExitCode::from(2);
    };
    if let Mode::CheckRuntime = mode {
        let tls = gio::TlsBackend::default().supports_tls();
        println!("Native WebKit TLS available={}", u8::from(tls));
        return if tls { ExitCode::SUCCESS } else { ExitCode::FAILURE };
    }

    // The Wayland app ID and X11 class of own windows, for window manager rules.
    glib::set_prgname(Some("pomlet-webview"));
    // Pages on Wayland render into the shm-only stage, where GSK's GPU
    // renderers only probe and fall back.
    if std::env::var_os("WAYLAND_DISPLAY").is_some() {
        if std::env::var_os("GSK_RENDERER").is_none() {
            // SAFETY: no other thread runs before GTK starts.
            unsafe { std::env::set_var("GSK_RENDERER", "cairo") };
        }

        // The cairo renderer reads WebKit's DMA-BUF frames by mapping them on
        // the CPU, which not every driver keeps coherent with GPU rendering:
        // under virtio-gpu with virgl every page arrives black. The web process
        // reads shared memory frames back through its own GL context instead.
        if std::env::var_os("WEBKIT_DMABUF_RENDERER_FORCE_SHM").is_none() {
            // SAFETY: as above.
            unsafe { std::env::set_var("WEBKIT_DMABUF_RENDERER_FORCE_SHM", "1") };
        }
    }
    if gtk4::init().is_err() {
        eprintln!("darling-native-webview: no display");
        return ExitCode::FAILURE;
    }
    // WebKitGTK scales pages by gtk-xft-dpi / 1024 / 96 without checking for
    // GTK's unset value -1, which hosts without XSETTINGS or a settings portal report. Every view
    // after the first then gets a NaN zoom and shows only its top-left pixel.
    if let Some(settings) = gtk4::Settings::default().filter(|settings| settings.gtk_xft_dpi() <= 0) {
        settings.set_gtk_xft_dpi(96 * 1024);
    }
    let Some(socket) = inherited(SOCKET_FD).and_then(|fd| gio::Socket::from_fd(fd).ok()) else {
        eprintln!("darling-native-webview: fd 3 is not a socket");
        return ExitCode::FAILURE;
    };

    let context = glib::MainContext::default();
    match mode {
        Mode::Serve(data) => context.block_on(serve(data, socket)),
        _ => context.block_on(fixture(socket)),
    }
}

/// Takes ownership of an inherited descriptor and keeps it from WebKit's children.
fn inherited(fd: RawFd) -> Option<OwnedFd> {
    // SAFETY: the launcher hands this descriptor to the helper alone.
    let borrowed = unsafe { BorrowedFd::borrow_raw(fd) };
    let flags = rustix::io::fcntl_getfd(borrowed).ok()?;
    rustix::io::fcntl_setfd(borrowed, flags | rustix::io::FdFlags::CLOEXEC).ok()?;
    // SAFETY: the descriptor is open and nothing else owns it.
    Some(unsafe { OwnedFd::from_raw_fd(fd) })
}

fn watch_signals(host: &Rc<Host>) -> std::io::Result<()> {
    for signal in [SIGTERM, SIGINT] {
        let host = host.clone();
        signals::watch(signal, move || {
            for view in host.views() {
                view.close();
            }
            std::process::exit(0);
        })?;
    }

    let probing = host.clone();
    signals::watch(SIGUSR2, move || probing.views().iter().for_each(view::View::probe))?;
    let drawing = host.clone();
    signals::watch(SIGWINCH, move || drawing.views().iter().for_each(|view| view.redraw()))
}

async fn fixture(socket: gio::Socket) -> ExitCode {
    let host = Host::new(None);
    if watch_signals(&host).is_err() {
        return ExitCode::FAILURE;
    }
    match session::serve(host, socket.connection_factory_create_connection()).await {
        Ok(()) => ExitCode::SUCCESS,
        Err(_) => ExitCode::FAILURE,
    }
}

async fn serve(data: PathBuf, socket: gio::Socket) -> ExitCode {
    let Some(_lock) = inherited(LOCK_FD) else {
        eprintln!("darling-native-webview: fd 4 is not the profile lock");
        return ExitCode::FAILURE;
    };
    let host = Host::new(Some(data));
    let listener = gio::SocketListener::new();
    if watch_signals(&host).is_err() || listener.add_socket(&socket, None::<&glib::Object>).is_err() {
        return ExitCode::FAILURE;
    }
    if announce_ready().is_err() {
        return ExitCode::FAILURE;
    }

    loop {
        let connection = match listener.accept_future().await {
            Ok((connection, _)) => connection,
            Err(_) => return ExitCode::FAILURE,
        };
        if connection::same_user(&connection) {
            // A misbehaving client loses only its own session.
            glib::spawn_future_local(session::serve(host.clone(), connection));
        }
    }
}

/// Prints the readiness line, then detaches stdout from the broker's pipe.
fn announce_ready() -> std::io::Result<()> {
    let mut stdout = std::io::stdout().lock();
    stdout.write_all(READY.as_bytes())?;
    stdout.flush()?;
    let null = std::fs::File::options().write(true).open("/dev/null")?;
    rustix::stdio::dup2_stdout(null.as_fd())?;
    Ok(())
}
