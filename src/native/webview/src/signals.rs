//! Unix signals delivered on the GLib main loop.

use std::os::fd::OwnedFd;
use std::os::unix::net::UnixStream;

use gio::prelude::*;

/// Runs `handler` on the main loop after each delivery of `signal`.
pub fn watch(signal: i32, mut handler: impl FnMut() + 'static) -> std::io::Result<()> {
    let (receiver, sender) = UnixStream::pair()?;
    sender.set_nonblocking(true)?;
    signal_hook::low_level::pipe::register(signal, sender)?;
    let socket = gio::Socket::from_fd(OwnedFd::from(receiver)).map_err(std::io::Error::other)?;
    let connection = socket.connection_factory_create_connection();

    glib::spawn_future_local(async move {
        let input = connection.input_stream();
        let mut buffer = vec![0; 64];
        // Coalesced deliveries arrive as several bytes in one read.
        while let Ok((returned, 1..)) = input.read_future(buffer, glib::Priority::DEFAULT).await {
            buffer = returned;
            handler();
        }
    });
    Ok(())
}
