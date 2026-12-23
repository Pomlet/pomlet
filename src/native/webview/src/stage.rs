//! A private compositor that renders views without a window on the desktop.
//!
//! A Wayland client cannot embed another client's surfaces, so on Wayland the helper does not
//! show its views itself. GTK opens a second display on this compositor, which offers only
//! shared-memory buffers. The compositor thread copies each view's surfaces and popups into one
//! bitmap, the canvas, and the main thread sends its damaged rectangles to the Cocoa client, which
//! draws them in its view and sends the view's input back.

use std::cell::RefCell;
use std::collections::HashMap;
use std::rc::{Rc, Weak};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

use futures_channel::mpsc;
use futures_util::StreamExt;
use smithay::delegate_compositor;
use smithay::delegate_cursor_shape;
use smithay::delegate_data_device;
use smithay::delegate_output;
use smithay::delegate_seat;
use smithay::delegate_shm;
use smithay::delegate_xdg_shell;
use smithay::desktop::{PopupKind, PopupManager, find_popup_root_surface, get_popup_toplevel_coords};
use smithay::backend::input::KeyState;
use smithay::input::keyboard::{FilterResult, Keycode, XkbConfig};
use smithay::input::pointer::{AxisFrame, ButtonEvent, CursorIcon, CursorImageStatus, MotionEvent};
use smithay::input::{Seat, SeatHandler, SeatState};
use smithay::output::{Mode, Output, PhysicalProperties, Scale, Subpixel};
use smithay::reexports::calloop::channel::{self, Channel, Event as ChannelEvent};
use smithay::reexports::calloop::timer::{TimeoutAction, Timer};
use smithay::reexports::calloop::{EventLoop, Interest, Mode as PollMode, PostAction, generic::Generic};
use smithay::reexports::wayland_protocols::xdg::shell::server::xdg_toplevel;
use smithay::reexports::wayland_server::backend::{ClientData, ClientId, DisconnectReason};
use smithay::reexports::wayland_server::protocol::wl_buffer::WlBuffer;
use smithay::reexports::wayland_server::protocol::wl_seat::WlSeat;
use smithay::reexports::wayland_server::protocol::wl_shm::Format;
use smithay::reexports::wayland_server::protocol::wl_surface::WlSurface;
use smithay::reexports::wayland_server::{Client, Display, DisplayHandle};
use smithay::utils::{Logical, Point, Rectangle, SERIAL_COUNTER, Size, Transform};
use smithay::wayland::buffer::BufferHandler;
use smithay::wayland::compositor::{
    BufferAssignment, CompositorClientState, CompositorHandler, CompositorState, Damage, SubsurfaceCachedState,
    SurfaceAttributes, TraversalAction, get_parent, with_states, with_surface_tree_upward,
};
use smithay::wayland::cursor_shape::CursorShapeManagerState;
use smithay::wayland::selection::SelectionHandler;
use smithay::wayland::selection::data_device::{
    ClientDndGrabHandler, DataDeviceHandler, DataDeviceState, ServerDndGrabHandler,
};
use smithay::wayland::output::{OutputHandler, OutputManagerState};
use smithay::wayland::shell::xdg::{
    PopupSurface, PositionerState, SurfaceCachedState, ToplevelSurface, XdgShellHandler, XdgShellState,
    XdgToplevelSurfaceData,
};
use smithay::wayland::shm::{ShmHandler, ShmState, with_buffer_contents};

use crate::keymap;

const TITLE_PREFIX: &str = "pomlet-stage-";
const FRAME_INTERVAL: Duration = Duration::from_millis(16);
/// Wayland's scroll distance of one wheel notch, in surface pixels.
const WHEEL_STEP: f64 = 15.0;

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Rect {
    pub x: i32,
    pub y: i32,
    pub width: i32,
    pub height: i32,
}

impl Rect {
    pub fn is_empty(&self) -> bool {
        self.width <= 0 || self.height <= 0
    }

    fn union(self, other: Rect) -> Rect {
        if self.is_empty() {
            return other;
        }
        if other.is_empty() {
            return self;
        }
        let (x, y) = (self.x.min(other.x), self.y.min(other.y));
        let right = (self.x + self.width).max(other.x + other.width);
        let bottom = (self.y + self.height).max(other.y + other.height);
        Rect { x, y, width: right - x, height: bottom - y }
    }

    pub fn intersection(self, other: Rect) -> Rect {
        let (x, y) = (self.x.max(other.x), self.y.max(other.y));
        let right = (self.x + self.width).min(other.x + other.width);
        let bottom = (self.y + self.height).min(other.y + other.height);
        Rect { x, y, width: (right - x).max(0), height: (bottom - y).max(0) }
    }

    fn contains(&self, x: f64, y: f64) -> bool {
        x >= self.x as f64 && y >= self.y as f64 && x < (self.x + self.width) as f64 && y < (self.y + self.height) as f64
    }
}

/// A view's composited pixels: premultiplied BGRA rows without padding.
#[derive(Default)]
pub struct Canvas {
    pub width: i32,
    pub height: i32,
    pub pixels: Vec<u8>,
    /// Changed since the main thread last took it.
    pub dirty: Rect,
    /// The main thread was told about the change and has not taken it yet; the page's next frame
    /// waits for it, which keeps a slow client from queuing frames.
    pub notified: bool,
}

impl Canvas {
    fn resize(&mut self, width: i32, height: i32) {
        if (width, height) != (self.width, self.height) {
            self.width = width;
            self.height = height;
            self.pixels = vec![0; (width.max(0) * height.max(0) * 4) as usize];
            self.dirty = self.bounds();
        }
    }

    pub fn bounds(&self) -> Rect {
        Rect { x: 0, y: 0, width: self.width, height: self.height }
    }

    /// The rows of a rectangle inside the canvas.
    pub fn copy(&self, rect: Rect) -> Vec<u8> {
        let mut out = Vec::with_capacity((rect.width * rect.height * 4) as usize);
        for row in rect.y..rect.y + rect.height {
            let start = ((row * self.width + rect.x) * 4) as usize;
            out.extend_from_slice(&self.pixels[start..start + (rect.width * 4) as usize]);
        }
        out
    }
}

/// What the stage tells a view on the main thread.
#[derive(Clone, Copy, Debug)]
pub enum Note {
    /// The canvas changed.
    Damaged,
    /// The pointer over the view wants this cursor (`protocol::Cursor` value).
    Cursor(u32),
}

/// Input for a view, in its canvas coordinates; key codes are evdev codes.
pub enum Input {
    Attach(u32, Arc<Mutex<Canvas>>, (i32, i32)),
    /// The size the client lays the view out at; the stage configures its toplevel to it.
    Resize(u32, i32, i32),
    Detach(u32),
    Pointer(u32, f64, f64),
    Leave(u32),
    Button(u32, u32, bool),
    /// Precise pixel deltas, or wheel notches when not precise.
    Scroll { key: u32, precise: bool, dx: f64, dy: f64 },
    Key(u32, u32, bool),
    Focus(u32, bool),
}

/// The main thread's handle of the compositor thread.
pub struct Stage {
    display: gtk4::gdk::Display,
    input: channel::Sender<Input>,
    sinks: RefCell<HashMap<u32, Box<dyn Fn(Note)>>>,
    last_key: std::cell::Cell<u32>,
}

impl Stage {
    /// Starts the compositor and opens it as a GTK display, or returns `None` when the helper is
    /// not on Wayland or the compositor cannot start.
    pub fn start() -> Option<Rc<Stage>> {
        if !gtk4::gdk::prelude::DisplayExtManual::backend(&gtk4::gdk::Display::default()?).is_wayland() {
            return None;
        }
        let keymap = keymap::host();
        let (input, inputs) = channel::channel();
        let (notes, mut received) = mpsc::unbounded::<(u32, Note)>();

        // The socket lives only until GTK has connected.
        let directory = tempdir()?;
        let path = directory.join("stage");
        let listener = std::os::unix::net::UnixListener::bind(&path).ok()?;
        let (started, ready) = std::sync::mpsc::channel();
        std::thread::Builder::new()
            .name("stage".into())
            .spawn(move || run(listener, inputs, notes, keymap, started))
            .ok()?;
        ready.recv().ok()?;
        let display = gtk4::gdk::Display::open(Some(path.to_str()?));
        let _ = std::fs::remove_file(&path);
        let _ = std::fs::remove_dir(&directory);
        let display = display?;

        // Where a page draws no background, its frames stay transparent for the client's view,
        // instead of showing the theme's window colour.
        let style = gtk4::CssProvider::new();
        style.load_from_string("window { background: none; }");
        gtk4::style_context_add_provider_for_display(&display, &style, gtk4::STYLE_PROVIDER_PRIORITY_APPLICATION);

        let stage = Rc::new(Stage {
            display,
            input,
            sinks: RefCell::default(),
            last_key: std::cell::Cell::new(0),
        });
        let weak = Rc::downgrade(&stage);
        glib::spawn_future_local(async move {
            while let Some((key, note)) = received.next().await {
                let Some(stage) = Weak::upgrade(&weak) else { break };
                if let Some(sink) = stage.sinks.borrow().get(&key) {
                    sink(note);
                }
            }
        });
        Some(stage)
    }

    pub fn display(&self) -> &gtk4::gdk::Display {
        &self.display
    }

    /// Registers a view; its GTK window must be titled with `title(key)`.
    pub fn attach(&self, sink: Box<dyn Fn(Note)>, size: (i32, i32)) -> (u32, Arc<Mutex<Canvas>>) {
        let key = self.last_key.get() + 1;
        self.last_key.set(key);
        let canvas = Arc::new(Mutex::new(Canvas::default()));
        self.sinks.borrow_mut().insert(key, sink);
        let _ = self.input.send(Input::Attach(key, canvas.clone(), size));
        (key, canvas)
    }

    pub fn detach(&self, key: u32) {
        self.sinks.borrow_mut().remove(&key);
        let _ = self.input.send(Input::Detach(key));
    }

    pub fn send(&self, input: Input) {
        let _ = self.input.send(input);
    }
}

pub fn title(key: u32) -> String {
    format!("{TITLE_PREFIX}{key}")
}

fn tempdir() -> Option<std::path::PathBuf> {
    use std::os::unix::fs::DirBuilderExt;

    let base = std::env::var_os("XDG_RUNTIME_DIR").map(std::path::PathBuf::from).unwrap_or_else(std::env::temp_dir);
    let directory = base.join(format!("pomlet-webview-{}", std::process::id()));
    let _ = std::fs::remove_dir_all(&directory);
    std::fs::DirBuilder::new().mode(0o700).create(&directory).ok()?;
    Some(directory)
}

struct Staged {
    canvas: Arc<Mutex<Canvas>>,
    toplevel: Option<ToplevelSurface>,
    focused: bool,
    size: (i32, i32),
}

struct State {
    display: DisplayHandle,
    compositor: CompositorState,
    shm: ShmState,
    xdg: XdgShellState,
    /// GTK needs a data device; the selection stays inside the stage.
    data_device: DataDeviceState,
    seats: SeatState<State>,
    seat: Seat<State>,
    popups: PopupManager,
    views: HashMap<u32, Staged>,
    /// Toplevels whose title does not name a view yet.
    unclaimed: Vec<ToplevelSurface>,
    /// The view under the pointer.
    hovered: Option<u32>,
    notes: mpsc::UnboundedSender<(u32, Note)>,
    clock: Instant,
}

#[derive(Default)]
struct StageClient {
    compositor: CompositorClientState,
}

impl ClientData for StageClient {
    fn initialized(&self, _: ClientId) {}
    fn disconnected(&self, _: ClientId, _: DisconnectReason) {}
}

/// A surface's last buffer, copied out of the client's memory.
#[derive(Default)]
struct Image {
    width: i32,
    height: i32,
    pixels: Vec<u8>,
}

type ImageCell = RefCell<Image>;

fn run(
    listener: std::os::unix::net::UnixListener,
    inputs: Channel<Input>,
    notes: mpsc::UnboundedSender<(u32, Note)>,
    keymap: Option<String>,
    started: std::sync::mpsc::Sender<()>,
) {
    let Ok(mut event_loop) = EventLoop::<State>::try_new() else { return };
    let Ok(display) = Display::<State>::new() else { return };
    let handle = display.handle();

    let mut seats = SeatState::new();
    let mut seat = seats.new_wl_seat(&handle, "stage");
    let xkb = XkbConfig::default();
    let Ok(keyboard) = seat.add_keyboard(xkb, 600, 25) else { return };
    seat.add_pointer();

    let output = Output::new(
        "stage".into(),
        PhysicalProperties { size: (0, 0).into(), subpixel: Subpixel::Unknown, make: "Pomlet".into(), model: "Stage".into() },
    );
    let _global = output.create_global::<State>(&handle);
    let mode = Mode { size: (4096, 4096).into(), refresh: 60_000 };
    output.change_current_state(Some(mode), Some(Transform::Normal), Some(Scale::Integer(1)), Some((0, 0).into()));
    output.set_preferred(mode);

    let mut state = State {
        compositor: CompositorState::new::<State>(&handle),
        shm: ShmState::new::<State>(&handle, [Format::Argb8888, Format::Xrgb8888]),
        xdg: XdgShellState::new::<State>(&handle),
        data_device: DataDeviceState::new::<State>(&handle),
        seats,
        seat,
        popups: PopupManager::default(),
        views: HashMap::new(),
        unclaimed: Vec::new(),
        hovered: None,
        notes,
        clock: Instant::now(),
        display: handle.clone(),
    };
    OutputManagerState::new_with_xdg_output::<State>(&handle);
    CursorShapeManagerState::new::<State>(&handle);
    if let Some(keymap) = keymap {
        // A keymap the compositor cannot compile leaves the default one.
        let _ = keyboard.set_keymap_from_string(&mut state, keymap);
    }

    let loop_handle = event_loop.handle();
    let listening = Generic::new(listener, Interest::READ, PollMode::Level);
    let _ = loop_handle.insert_source(listening, |_, listener, state: &mut State| {
        if let Ok((stream, _)) = listener.accept() {
            let _ = state.display.insert_client(stream, Arc::new(StageClient::default()));
        }
        Ok(PostAction::Continue)
    });
    let display_source = Generic::new(display, Interest::READ, PollMode::Level);
    let _ = loop_handle.insert_source(display_source, |_, display, state: &mut State| {
        // SAFETY: the display is not dropped while the event loop dispatches it.
        unsafe { display.get_mut().dispatch_clients(state).ok() };
        Ok(PostAction::Continue)
    });
    let _ = loop_handle.insert_source(inputs, |event, _, state: &mut State| match event {
        ChannelEvent::Msg(input) => state.input(input),
        // The main thread is gone; the process is exiting.
        ChannelEvent::Closed => {}
    });
    let _ = loop_handle.insert_source(Timer::from_duration(FRAME_INTERVAL), |_, _, state: &mut State| {
        state.send_frames();
        TimeoutAction::ToDuration(FRAME_INTERVAL)
    });

    let _ = started.send(());
    loop {
        if event_loop.dispatch(None, &mut state).is_err() {
            return;
        }
        let _ = state.display.flush_clients();
        state.popups.cleanup();
    }
}

impl State {
    fn time(&self) -> u32 {
        self.clock.elapsed().as_millis() as u32
    }

    fn input(&mut self, input: Input) {
        let serial = SERIAL_COUNTER.next_serial();
        let time = self.time();
        match input {
            Input::Attach(key, canvas, size) => {
                self.views.insert(key, Staged { canvas, toplevel: None, focused: false, size });
                for toplevel in std::mem::take(&mut self.unclaimed) {
                    self.claim(toplevel);
                }
            }
            Input::Detach(key) => {
                self.views.remove(&key);
                if self.hovered == Some(key) {
                    self.hovered = None;
                }
            }
            Input::Pointer(key, x, y) => {
                let focus = self.under(key, x, y);
                self.hovered = Some(key);
                let pointer = self.seat.get_pointer().expect("the seat has a pointer");
                let event = MotionEvent { location: (x, y).into(), serial, time };
                pointer.motion(self, focus, &event);
                pointer.frame(self);
            }
            Input::Leave(key) if self.hovered == Some(key) => {
                self.hovered = None;
                let pointer = self.seat.get_pointer().expect("the seat has a pointer");
                let location = pointer.current_location();
                pointer.motion(self, None, &MotionEvent { location, serial, time });
                pointer.frame(self);
            }
            Input::Leave(_) => {}
            Input::Button(key, button, pressed) => {
                if pressed {
                    self.dismiss_popups_outside(key);
                }
                let pointer = self.seat.get_pointer().expect("the seat has a pointer");
                let state = if pressed { smithay::backend::input::ButtonState::Pressed } else { smithay::backend::input::ButtonState::Released };
                pointer.button(self, &ButtonEvent { serial, time, button, state });
                pointer.frame(self);
            }
            Input::Scroll { key, .. } if self.hovered != Some(key) => {}
            Input::Scroll { precise, dx, dy, .. } => {
                use smithay::backend::input::{Axis, AxisSource};

                let pointer = self.seat.get_pointer().expect("the seat has a pointer");
                let mut frame = AxisFrame::new(time).source(if precise { AxisSource::Finger } else { AxisSource::Wheel });
                for (axis, delta) in [(Axis::Horizontal, dx), (Axis::Vertical, dy)] {
                    if delta == 0.0 {
                        continue;
                    }
                    if precise {
                        frame = frame.value(axis, delta);
                    } else {
                        frame = frame.value(axis, delta * WHEEL_STEP).v120(axis, (delta * 120.0).round() as i32);
                    }
                }
                pointer.axis(self, frame);
                pointer.frame(self);
            }
            Input::Key(key, code, pressed) => {
                if !self.views.get(&key).is_some_and(|view| view.focused) {
                    return;
                }
                let keyboard = self.seat.get_keyboard().expect("the seat has a keyboard");
                let state = if pressed { KeyState::Pressed } else { KeyState::Released };
                keyboard.input::<(), _>(self, Keycode::new(code + 8), state, serial, time, |_, _, _| FilterResult::Forward);
            }
            Input::Focus(key, focused) => self.focus(key, focused),
            Input::Resize(key, width, height) => {
                let Some(view) = self.views.get_mut(&key) else { return };
                view.size = (width, height);
                if let Some(toplevel) = &view.toplevel {
                    configure_size(toplevel, view.size);
                }
            }
        }
    }

    /// Hands a toplevel to the view its title names.
    fn claim(&mut self, toplevel: ToplevelSurface) {
        let title = with_states(toplevel.wl_surface(), |states| {
            states.data_map.get::<XdgToplevelSurfaceData>().and_then(|data| data.lock().unwrap().title.clone())
        });
        let key = title.as_deref().and_then(|title| title.strip_prefix(TITLE_PREFIX)).and_then(|key| key.parse().ok());
        match key.and_then(|key| self.views.get_mut(&key)) {
            Some(view) => {
                configure_size(&toplevel, view.size);
                view.toplevel = Some(toplevel);
            }
            None => self.unclaimed.push(toplevel),
        }
    }

    fn view_of(&self, surface: &WlSurface) -> Option<u32> {
        let mut root = surface.clone();
        loop {
            if let Some(parent) = get_parent(&root) {
                root = parent;
            } else if let Some(popup) = self.popups.find_popup(&root) {
                root = find_popup_root_surface(&popup).ok()?;
            } else {
                break;
            }
        }
        self.views
            .iter()
            .find(|(_, view)| view.toplevel.as_ref().is_some_and(|toplevel| toplevel.wl_surface() == &root))
            .map(|(key, _)| *key)
    }

    fn focus(&mut self, key: u32, focused: bool) {
        let Some(view) = self.views.get_mut(&key) else { return };
        view.focused = focused;
        let Some(toplevel) = view.toplevel.clone() else { return };
        toplevel.with_pending_state(|state| {
            if focused {
                state.states.set(xdg_toplevel::State::Activated);
            } else {
                state.states.unset(xdg_toplevel::State::Activated);
            }
        });
        toplevel.send_pending_configure();

        let keyboard = self.seat.get_keyboard().expect("the seat has a keyboard");
        let serial = SERIAL_COUNTER.next_serial();
        if focused {
            keyboard.set_focus(self, Some(toplevel.wl_surface().clone()), serial);
        } else if keyboard.current_focus().is_some_and(|surface| self.view_of(&surface) == Some(key)) {
            keyboard.set_focus(self, None, serial);
        }
    }

    /// The surfaces of a view from bottom to top, with their origins in canvas coordinates.
    fn layers(&self, key: u32) -> Vec<(WlSurface, Point<i32, Logical>)> {
        let Some(toplevel) = self.views.get(&key).and_then(|view| view.toplevel.clone()) else { return Vec::new() };
        let root = toplevel.wl_surface();
        let mut layers = Vec::new();
        tree(root, Point::from((0, 0)) - geometry(root).loc, &mut layers);
        for (popup, offset) in PopupManager::popups_for_surface(root) {
            let surface = popup.wl_surface();
            tree(surface, offset - popup.geometry().loc, &mut layers);
        }
        layers
    }

    fn under(&self, key: u32, x: f64, y: f64) -> Option<(WlSurface, Point<f64, Logical>)> {
        self.layers(key).into_iter().rev().find_map(|(surface, origin)| {
            let (width, height) = image_size(&surface);
            let area = Rect { x: origin.x, y: origin.y, width, height };
            area.contains(x, y).then(|| (surface, origin.to_f64()))
        })
    }

    fn dismiss_popups_outside(&mut self, key: u32) {
        let Some(root) = self.views.get(&key).and_then(|view| view.toplevel.as_ref()).map(|toplevel| toplevel.wl_surface().clone()) else {
            return;
        };
        let pointer = self.seat.get_pointer().expect("the seat has a pointer");
        let location = pointer.current_location();
        let inside = self
            .under(key, location.x, location.y)
            .is_some_and(|(surface, _)| self.popups.find_popup(&surface).is_some());
        if inside {
            return;
        }
        for (popup, _) in PopupManager::popups_for_surface(&root) {
            if let PopupKind::Xdg(popup) = popup {
                popup.send_popup_done();
            }
        }
    }

    /// Recomposites part of a view and tells the main thread.
    fn redraw(&mut self, key: u32, damage: Option<Rect>) {
        let layers = self.layers(key);
        let Some(view) = self.views.get(&key) else { return };
        let Some(toplevel) = &view.toplevel else { return };
        let size = geometry(toplevel.wl_surface()).size;
        let mut canvas = view.canvas.lock().unwrap();
        canvas.resize(size.w, size.h);
        let area = damage.unwrap_or(canvas.bounds()).intersection(canvas.bounds());
        if area.is_empty() {
            return;
        }

        let stride = canvas.width as usize * 4;
        for row in area.y..area.y + area.height {
            let start = row as usize * stride + area.x as usize * 4;
            canvas.pixels[start..start + area.width as usize * 4].fill(0);
        }
        for (surface, origin) in &layers {
            with_states(surface, |states| {
                let Some(image) = states.data_map.get::<ImageCell>() else { return };
                blend(&mut canvas, &image.borrow(), *origin, area);
            });
        }
        canvas.dirty = canvas.dirty.union(area);
        if !canvas.notified {
            canvas.notified = true;
            let _ = self.notes.unbounded_send((key, Note::Damaged));
        }
    }

    /// Lets the pages of views the client has caught up with draw their next frame.
    fn send_frames(&mut self) {
        let time = self.time();
        let ready: Vec<u32> = self
            .views
            .iter()
            .filter(|(_, view)| !view.canvas.lock().unwrap().notified)
            .map(|(key, _)| *key)
            .collect();
        for key in ready {
            for (surface, _) in self.layers(key) {
                with_states(&surface, |states| {
                    let mut attributes = states.cached_state.get::<SurfaceAttributes>();
                    for callback in attributes.current().frame_callbacks.drain(..) {
                        callback.done(time);
                    }
                });
            }
        }
    }

    fn reconstrain(&self, popup: &PopupSurface, positioner: PositionerState) {
        let parent = get_popup_toplevel_coords(&PopupKind::Xdg(popup.clone()));
        let key = popup.get_parent_surface().and_then(|parent| self.view_of(&parent));
        let geometry = match key.and_then(|key| self.views.get(&key)) {
            Some(view) => {
                let canvas = view.canvas.lock().unwrap();
                let bounds = Rectangle::new((-parent.x, -parent.y).into(), (canvas.width, canvas.height).into());
                positioner.get_unconstrained_geometry(bounds)
            }
            None => positioner.get_geometry(),
        };
        popup.with_pending_state(|state| {
            state.geometry = geometry;
            state.positioner = positioner;
        });
    }
}

/// A surface tree from bottom to top, with each surface's origin.
fn tree(root: &WlSurface, origin: Point<i32, Logical>, layers: &mut Vec<(WlSurface, Point<i32, Logical>)>) {
    with_surface_tree_upward(
        root,
        origin,
        |surface, states, parent| {
            let mut location = *parent;
            if surface != root {
                location += states.cached_state.get::<SubsurfaceCachedState>().current().location;
            }
            TraversalAction::DoChildren(location)
        },
        |surface, states, parent| {
            let mut location = *parent;
            if surface != root {
                location += states.cached_state.get::<SubsurfaceCachedState>().current().location;
            }
            layers.push((surface.clone(), location));
        },
        |_, _, _| true,
    );
}

/// A surface's window geometry, or its buffer's extent without one.
/// Fixes a toplevel's size; GTK would otherwise grow it to the page's natural size.
fn configure_size(toplevel: &ToplevelSurface, (width, height): (i32, i32)) {
    toplevel.with_pending_state(|state| state.size = Some((width, height).into()));
    if toplevel.is_initial_configure_sent() {
        toplevel.send_pending_configure();
    }
}

fn geometry(surface: &WlSurface) -> Rectangle<i32, Logical> {
    let declared = with_states(surface, |states| states.cached_state.get::<SurfaceCachedState>().current().geometry);
    declared.unwrap_or_else(|| {
        let (width, height) = image_size(surface);
        Rectangle::new((0, 0).into(), Size::from((width, height)))
    })
}

fn image_size(surface: &WlSurface) -> (i32, i32) {
    with_states(surface, |states| {
        states.data_map.get::<ImageCell>().map_or((0, 0), |image| {
            let image = image.borrow();
            (image.width, image.height)
        })
    })
}

/// Composites an image over the canvas inside `area`.
fn blend(canvas: &mut Canvas, image: &Image, origin: Point<i32, Logical>, area: Rect) {
    let place = Rect { x: origin.x, y: origin.y, width: image.width, height: image.height };
    let clip = place.intersection(area);
    if clip.is_empty() {
        return;
    }
    let width = canvas.width as usize;
    for row in clip.y..clip.y + clip.height {
        let source = ((row - origin.y) * image.width + clip.x - origin.x) as usize * 4;
        let target = (row as usize * width + clip.x as usize) * 4;
        let count = clip.width as usize * 4;
        let source = &image.pixels[source..source + count];
        let target = &mut canvas.pixels[target..target + count];
        for (out, pixel) in target.chunks_exact_mut(4).zip(source.chunks_exact(4)) {
            let alpha = pixel[3] as u32;
            if alpha == 255 {
                out.copy_from_slice(pixel);
            } else if alpha != 0 {
                for channel in 0..4 {
                    out[channel] = (pixel[channel] as u32 + out[channel] as u32 * (255 - alpha) / 255) as u8;
                }
            }
        }
    }
}

/// Copies a surface's new buffer, releases it, and returns the damaged area in surface
/// coordinates.
fn import(surface: &WlSurface) -> Option<Rect> {
    with_states(surface, |states| {
        states.data_map.insert_if_missing(ImageCell::default);
        let mut image = states.data_map.get::<ImageCell>().unwrap().borrow_mut();
        let mut attributes = states.cached_state.get::<SurfaceAttributes>();
        let attributes = attributes.current();
        let damage = attributes.damage.drain(..).fold(Rect::default(), |area, damage| {
            let rect = match damage {
                Damage::Surface(rect) => Rect { x: rect.loc.x, y: rect.loc.y, width: rect.size.w, height: rect.size.h },
                Damage::Buffer(rect) => Rect { x: rect.loc.x, y: rect.loc.y, width: rect.size.w, height: rect.size.h },
            };
            area.union(rect)
        });

        match attributes.buffer.take() {
            Some(BufferAssignment::NewBuffer(buffer)) => {
                let old = Rect { x: 0, y: 0, width: image.width, height: image.height };
                let resized = copy_buffer(&buffer, &mut image, damage);
                buffer.release();
                let current = Rect { x: 0, y: 0, width: image.width, height: image.height };
                Some(if resized { old.union(current) } else { damage.intersection(current) })
            }
            Some(BufferAssignment::Removed) => {
                let old = Rect { x: 0, y: 0, width: image.width, height: image.height };
                *image = Image::default();
                Some(old)
            }
            None => None,
        }
    })
}

/// Returns whether the buffer's size differs from the image's, in which case all of it is copied.
fn copy_buffer(buffer: &WlBuffer, image: &mut Image, damage: Rect) -> bool {
    with_buffer_contents(buffer, |pool, length, data| {
        let resized = (data.width, data.height) != (image.width, image.height);
        let needed = data.offset as usize + data.stride as usize * data.height as usize;
        if data.width <= 0 || data.height <= 0 || data.stride < data.width * 4 || needed > length {
            *image = Image::default();
            return resized;
        }
        if resized {
            *image = Image { width: data.width, height: data.height, pixels: vec![0; (data.width * data.height * 4) as usize] };
        }
        let whole = Rect { x: 0, y: 0, width: data.width, height: data.height };
        let area = if resized { whole } else { damage.intersection(whole) };
        let opaque = data.format == Format::Xrgb8888;
        for row in area.y..area.y + area.height {
            let source = data.offset as usize + row as usize * data.stride as usize + area.x as usize * 4;
            let target = (row * data.width + area.x) as usize * 4;
            let count = area.width as usize * 4;
            let target = &mut image.pixels[target..target + count];
            // SAFETY: the row lies inside the pool, which the client may change concurrently; the
            // bytes are copied, never referenced.
            unsafe { std::ptr::copy_nonoverlapping(pool.add(source), target.as_mut_ptr(), count) };
            if opaque {
                target.chunks_exact_mut(4).for_each(|pixel| pixel[3] = 255);
            }
        }
        resized
    })
    .unwrap_or(false)
}

impl CompositorHandler for State {
    fn compositor_state(&mut self) -> &mut CompositorState {
        &mut self.compositor
    }

    fn client_compositor_state<'a>(&self, client: &'a Client) -> &'a CompositorClientState {
        &client.get_data::<StageClient>().expect("stage clients carry their state").compositor
    }

    fn commit(&mut self, surface: &WlSurface) {
        let damage = import(surface);
        self.popups.commit(surface);

        if let Some(toplevel) = self.views.values().filter_map(|view| view.toplevel.as_ref()).find(|t| t.wl_surface() == surface)
            .cloned()
            .or_else(|| self.unclaimed.iter().find(|t| t.wl_surface() == surface).cloned())
        {
            if !toplevel.is_initial_configure_sent() {
                toplevel.send_configure();
            }
        }
        if let Some(PopupKind::Xdg(popup)) = self.popups.find_popup(surface) {
            if !popup.is_initial_configure_sent() {
                let _ = popup.send_configure();
            }
        }

        let Some(key) = self.view_of(surface) else { return };
        let origin = self.layers(key).into_iter().find(|(layer, _)| layer == surface).map(|(_, origin)| origin);
        let area = match (damage, origin) {
            (Some(damage), Some(origin)) => Some(Rect { x: damage.x + origin.x, y: damage.y + origin.y, ..damage }),
            // A surface that left the view or changed its role: redraw everything.
            _ => None,
        };
        if damage.is_some() || origin.is_none() {
            self.redraw(key, area);
        }
    }
}

impl BufferHandler for State {
    fn buffer_destroyed(&mut self, _: &WlBuffer) {}
}

impl ShmHandler for State {
    fn shm_state(&self) -> &ShmState {
        &self.shm
    }
}

impl XdgShellHandler for State {
    fn xdg_shell_state(&mut self) -> &mut XdgShellState {
        &mut self.xdg
    }

    fn new_toplevel(&mut self, surface: ToplevelSurface) {
        self.claim(surface);
    }

    fn title_changed(&mut self, surface: ToplevelSurface) {
        if let Some(index) = self.unclaimed.iter().position(|toplevel| toplevel == &surface) {
            self.unclaimed.remove(index);
            self.claim(surface);
        }
    }

    fn toplevel_destroyed(&mut self, surface: ToplevelSurface) {
        self.unclaimed.retain(|toplevel| toplevel != &surface);
        for view in self.views.values_mut() {
            if view.toplevel.as_ref() == Some(&surface) {
                view.toplevel = None;
            }
        }
    }

    fn new_popup(&mut self, surface: PopupSurface, positioner: PositionerState) {
        self.reconstrain(&surface, positioner);
        let _ = self.popups.track_popup(PopupKind::Xdg(surface));
    }

    fn reposition_request(&mut self, surface: PopupSurface, positioner: PositionerState, token: u32) {
        self.reconstrain(&surface, positioner);
        surface.send_repositioned(token);
    }

    fn grab(&mut self, surface: PopupSurface, _: WlSeat, _: smithay::utils::Serial) {
        // A popup that grabs, such as a menu, takes the keyboard of its focused view.
        let key = surface.get_parent_surface().and_then(|parent| self.view_of(&parent));
        if key.and_then(|key| self.views.get(&key)).is_some_and(|view| view.focused) {
            let keyboard = self.seat.get_keyboard().expect("the seat has a keyboard");
            keyboard.set_focus(self, Some(surface.wl_surface().clone()), SERIAL_COUNTER.next_serial());
        }
    }

    fn popup_destroyed(&mut self, surface: PopupSurface) {
        let Some(key) = surface.get_parent_surface().and_then(|parent| self.view_of(&parent)) else { return };
        let keyboard = self.seat.get_keyboard().expect("the seat has a keyboard");
        if keyboard.current_focus().as_ref() == Some(surface.wl_surface()) {
            let toplevel = self.views.get(&key).and_then(|view| view.toplevel.as_ref()).map(|t| t.wl_surface().clone());
            keyboard.set_focus(self, toplevel, SERIAL_COUNTER.next_serial());
        }
        self.redraw(key, None);
    }
}

impl SeatHandler for State {
    type KeyboardFocus = WlSurface;
    type PointerFocus = WlSurface;
    type TouchFocus = WlSurface;

    fn seat_state(&mut self) -> &mut SeatState<State> {
        &mut self.seats
    }

    fn cursor_image(&mut self, _: &Seat<Self>, image: CursorImageStatus) {
        let Some(key) = self.hovered else { return };
        let shape = match image {
            CursorImageStatus::Hidden => crate::protocol::Cursor::Hidden,
            CursorImageStatus::Named(icon) => cursor(icon),
            CursorImageStatus::Surface(_) => crate::protocol::Cursor::Arrow,
        };
        let _ = self.notes.unbounded_send((key, Note::Cursor(shape as u32)));
    }
}

fn cursor(icon: CursorIcon) -> crate::protocol::Cursor {
    use crate::protocol::Cursor;

    match icon {
        CursorIcon::Pointer => Cursor::PointingHand,
        CursorIcon::Text | CursorIcon::VerticalText => Cursor::IBeam,
        CursorIcon::Crosshair | CursorIcon::Cell => Cursor::Crosshair,
        CursorIcon::NotAllowed | CursorIcon::NoDrop => Cursor::NotAllowed,
        CursorIcon::Grab => Cursor::OpenHand,
        CursorIcon::Grabbing | CursorIcon::Move | CursorIcon::AllScroll => Cursor::ClosedHand,
        CursorIcon::EwResize | CursorIcon::ColResize | CursorIcon::EResize | CursorIcon::WResize => Cursor::ResizeLeftRight,
        CursorIcon::NsResize | CursorIcon::RowResize | CursorIcon::NResize | CursorIcon::SResize => Cursor::ResizeUpDown,
        _ => Cursor::Arrow,
    }
}

impl OutputHandler for State {}

impl SelectionHandler for State {
    type SelectionUserData = ();
}

impl DataDeviceHandler for State {
    fn data_device_state(&self) -> &DataDeviceState {
        &self.data_device
    }
}

impl ClientDndGrabHandler for State {}
impl ServerDndGrabHandler for State {}

impl smithay::wayland::tablet_manager::TabletSeatHandler for State {}

delegate_compositor!(State);
delegate_shm!(State);
delegate_xdg_shell!(State);
delegate_seat!(State);
delegate_output!(State);
delegate_cursor_shape!(State);
delegate_data_device!(State);

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn rectangles() {
        let a = Rect { x: 0, y: 0, width: 10, height: 10 };
        let b = Rect { x: 5, y: 5, width: 10, height: 10 };
        assert_eq!(a.union(b), Rect { x: 0, y: 0, width: 15, height: 15 });
        assert_eq!(a.intersection(b), Rect { x: 5, y: 5, width: 5, height: 5 });
        assert_eq!(a.union(Rect::default()), a);
        assert!(a.intersection(Rect { x: 20, ..a }).is_empty());
    }

    #[test]
    fn blends_premultiplied_pixels() {
        let mut canvas = Canvas::default();
        canvas.resize(2, 1);
        canvas.pixels = vec![0, 0, 200, 255, 0, 0, 200, 255];
        let image = Image { width: 2, height: 1, pixels: vec![100, 0, 0, 255, 50, 0, 0, 128] };
        let bounds = canvas.bounds();
        blend(&mut canvas, &image, (0, 0).into(), bounds);
        assert_eq!(&canvas.pixels[..4], &[100, 0, 0, 255]);
        assert_eq!(&canvas.pixels[4..], &[50, 0, 99, 255]);
    }
}
