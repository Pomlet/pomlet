//! The desktop's keyboard layout, for pages on the stage.
//!
//! The Cocoa client forwards physical keys, so the stage translates them with the keymap the
//! desktop compositor gives its clients.

use std::os::fd::OwnedFd;
use std::os::unix::fs::FileExt;

use wayland_client::protocol::{wl_keyboard, wl_registry, wl_seat};
use wayland_client::{Connection, Dispatch, QueueHandle, WEnum};

/// Bounds the keymap read from the compositor.
const MAX_KEYMAP: u32 = 4 << 20;

#[derive(Default)]
struct Probe {
    seat: Option<wl_seat::WlSeat>,
    keyboard: Option<wl_keyboard::WlKeyboard>,
    keymap: Option<String>,
}

/// The desktop's XKB keymap, or `None` without a Wayland keyboard.
pub fn host() -> Option<String> {
    let connection = Connection::connect_to_env().ok()?;
    let mut queue = connection.new_event_queue();
    let handle = queue.handle();
    connection.display().get_registry(&handle, ());
    let mut probe = Probe::default();
    // The registry, then the seat's capabilities, then the keymap.
    for _ in 0..3 {
        queue.roundtrip(&mut probe).ok()?;
        if probe.keymap.is_some() {
            break;
        }
    }
    probe.keymap
}

impl Dispatch<wl_registry::WlRegistry, ()> for Probe {
    fn event(probe: &mut Self, registry: &wl_registry::WlRegistry, event: wl_registry::Event, _: &(), _: &Connection, handle: &QueueHandle<Self>) {
        if let wl_registry::Event::Global { name, interface, version } = event {
            if interface == "wl_seat" && probe.seat.is_none() {
                probe.seat = Some(registry.bind(name, version.min(5), handle, ()));
            }
        }
    }
}

impl Dispatch<wl_seat::WlSeat, ()> for Probe {
    fn event(probe: &mut Self, seat: &wl_seat::WlSeat, event: wl_seat::Event, _: &(), _: &Connection, handle: &QueueHandle<Self>) {
        if let wl_seat::Event::Capabilities { capabilities: WEnum::Value(capabilities) } = event {
            if capabilities.contains(wl_seat::Capability::Keyboard) && probe.keyboard.is_none() {
                probe.keyboard = Some(seat.get_keyboard(handle, ()));
            }
        }
    }
}

impl Dispatch<wl_keyboard::WlKeyboard, ()> for Probe {
    fn event(probe: &mut Self, _: &wl_keyboard::WlKeyboard, event: wl_keyboard::Event, _: &(), _: &Connection, _: &QueueHandle<Self>) {
        if let wl_keyboard::Event::Keymap { format: WEnum::Value(wl_keyboard::KeymapFormat::XkbV1), fd, size } = event {
            probe.keymap = read(fd, size);
        }
    }
}

fn read(fd: OwnedFd, size: u32) -> Option<String> {
    if size > MAX_KEYMAP {
        return None;
    }
    // Compositors may hand every client the same open file, so reading must not move its offset.
    let mut text = vec![0; size as usize];
    std::fs::File::from(fd).read_exact_at(&mut text, 0).ok()?;
    while text.last() == Some(&0) {
        text.pop();
    }
    String::from_utf8(text).ok()
}

/// Evdev codes by macOS virtual key code, the inverse of Cocotron's `x11ToCarbon`; 0 is unmapped
/// except for kVK_ANSI_A at index 0.
#[rustfmt::skip]
const EVDEV: [u8; 128] = [
    30, 31, 32, 33, 35, 34, 44, 45, 46, 47, 86, 48, 16, 17, 18, 19,
    21, 20, 2, 3, 4, 5, 7, 6, 13, 10, 8, 12, 9, 11, 27, 24,
    22, 26, 23, 25, 28, 38, 36, 40, 37, 39, 43, 51, 53, 49, 50, 52,
    15, 57, 41, 14, 0, 1, 126, 125, 42, 58, 56, 29, 54, 100, 97, 0,
    187, 83, 0, 55, 0, 78, 0, 69, 115, 114, 113, 98, 96, 0, 74, 188,
    189, 117, 82, 79, 80, 81, 75, 76, 77, 71, 190, 72, 73, 0, 0, 0,
    63, 64, 65, 61, 66, 67, 0, 87, 0, 99, 186, 70, 0, 68, 0, 88,
    0, 119, 110, 102, 104, 111, 62, 107, 60, 109, 59, 105, 106, 108, 103, 0,
];

/// The evdev code of the physical key a macOS virtual key code names.
pub fn evdev(mac: u32) -> Option<u32> {
    let code = *EVDEV.get(mac as usize)?;
    (code != 0).then_some(code as u32)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn maps_mac_key_codes() {
        assert_eq!(evdev(0x00), Some(30)); // A
        assert_eq!(evdev(0x24), Some(28)); // Return
        assert_eq!(evdev(0x0A), Some(86)); // ISO section, the key left of Z
        assert_eq!(evdev(0x3A), Some(56)); // Option
        assert_eq!(evdev(0x34), None);
        assert_eq!(evdev(200), None);
    }
}
