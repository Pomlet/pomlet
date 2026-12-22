//! Native WebKit, system-browser sign-in and keychain-key helpers, and the session bus relay.
//!
//! Their sockets live inside the prefix, where Darling programs reach them. This process owns the
//! listening sockets and passes them to the helpers, which inherit the container's resource budget
//! when its cgroup is delegated. No transport bytes, URIs or account data pass through here.

use std::collections::BTreeMap;
use std::env;
use std::fs::{self, File, OpenOptions};
use std::io::Read;
use std::os::fd::{AsRawFd, OwnedFd, RawFd};
use std::os::unix::fs::{DirBuilderExt, MetadataExt, OpenOptionsExt, PermissionsExt};
use std::os::unix::net::{UnixListener, UnixStream};
use std::os::unix::process::CommandExt;
use std::path::{Path, PathBuf};
use std::process::{Child, Command, Stdio};
use std::thread::sleep;
use std::time::{Duration, Instant};

use anyhow::{bail, Context, Result};
use rustix::event::{poll, PollFd, PollFlags, Timespec};
use rustix::fs::{flock, FlockOperation, Mode};

use crate::bus;
use crate::container::Runtime;
use crate::paths;
use crate::profile::Profile;
use crate::session::{self, Session};
use crate::shared::{self, Lease, Process, Record};

const BUS_CONFIG: &str = r#"<busconfig><type>session</type><listen>unix:tmpdir=/tmp</listen><policy context="default"><allow own="*"/><allow send_destination="*"/><allow receive_sender="*"/></policy></busconfig>"#;

pub struct Helpers<'a> {
    session: &'a Session,
    /// The sockets of this session, by name, with their inodes.
    sockets: Vec<(String, u64)>,
    /// This session's directory, open, since its path through /proc/PID/root stops resolving when
    /// another session shuts Darling down; and its parent, from which it is removed.
    directory: Option<(File, File, String)>,
    shared: Vec<Lease>,
}

/// A path that reaches NAME in the directory open as FD; it stays shorter than the sockaddr_un
/// limit, which the prefix's host path can exceed.
fn short_path(directory: &File, name: &str) -> PathBuf {
    PathBuf::from(format!("/proc/self/fd/{}/{name}", directory.as_raw_fd()))
}

fn private_directory(path: &Path) -> Result<()> {
    fs::DirBuilder::new().recursive(true).mode(0o700).create(path)?;
    fs::set_permissions(path, fs::Permissions::from_mode(0o700))?;
    Ok(())
}

/// Reads one line from the child within the timeout.
fn ready_line(child: &mut Child, timeout: Duration) -> Option<String> {
    let stdout = child.stdout.as_mut()?;
    let deadline = Instant::now() + timeout;
    let mut line = Vec::new();
    loop {
        let left = deadline.checked_duration_since(Instant::now())?;
        let mut fds = [PollFd::new(stdout, PollFlags::IN)];
        let wait = Timespec { tv_sec: left.as_secs() as i64, tv_nsec: left.subsec_nanos() as i64 };
        if poll(&mut fds, Some(&wait)).ok()? == 0 {
            return None;
        }
        let mut byte = [0u8];
        if stdout.read(&mut byte).ok()? == 0 {
            return None;
        }
        if byte[0] == b'\n' {
            return String::from_utf8(line).ok();
        }
        line.push(byte[0]);
    }
}

/// Spawns a helper in its own session with FDS at the given numbers and waits for its first
/// line: READY, or any line when READY is empty. Returns None after reaping a helper that did not
/// report it.
fn spawn(mut command: Command, fds: &[(RawFd, RawFd)], procs: Option<&File>, ready: &str, seconds: u64) -> Result<Option<(Child, String)>> {
    let name = Path::new(command.get_program()).file_name().unwrap_or_default().to_string_lossy().into_owned();
    // Sources are duplicated above the targets first, so no dup2 overwrites a later source.
    let sources: Vec<(RawFd, OwnedFd)> = fds
        .iter()
        .map(|&(target, source)| {
            // SAFETY: the caller's descriptors stay open until this function returns.
            let borrowed = unsafe { std::os::fd::BorrowedFd::borrow_raw(source) };
            Ok((target, rustix::io::fcntl_dupfd_cloexec(borrowed, 10)?))
        })
        .collect::<Result<_>>()?;
    let raw: Vec<(RawFd, RawFd)> = sources.iter().map(|(target, fd)| (*target, fd.as_raw_fd())).collect();
    let procs = procs.map(|file| file.as_raw_fd());
    command.stdin(Stdio::null()).stdout(Stdio::piped());
    // SAFETY: the hook runs in the forked child and calls only async-signal-safe functions.
    unsafe {
        command.pre_exec(move || {
            if libc::setsid() < 0 {
                return Err(std::io::Error::last_os_error());
            }
            if let Some(procs) = procs {
                libc::write(procs, b"0".as_ptr().cast(), 1);
            }
            for &(target, source) in &raw {
                if libc::dup2(source, target) < 0 {
                    return Err(std::io::Error::last_os_error());
                }
            }
            Ok(())
        });
    }
    let mut child = command.spawn().with_context(|| format!("cannot start {name}"))?;
    drop(sources);
    let line = ready_line(&mut child, Duration::from_secs(seconds));
    child.stdout = None;
    match line {
        Some(line) if (ready.is_empty() && !line.is_empty()) || (!ready.is_empty() && line == ready) => Ok(Some((child, line))),
        _ => {
            // A helper that closed its output without READY is exiting; one that is silent is killed.
            let deadline = Instant::now() + Duration::from_secs(1);
            while matches!(child.try_wait(), Ok(None)) && Instant::now() < deadline {
                sleep(Duration::from_millis(20));
            }
            if matches!(child.try_wait(), Ok(None)) {
                // SAFETY: kill(2) takes no pointers; the helper leads its own process group.
                unsafe { libc::kill(-(child.id() as i32), libc::SIGKILL) };
            }
            child.wait()?;
            Ok(None)
        }
    }
}

/// Spawns a helper that the sessions of the prefix share and adds it to RECORD; fails unless it
/// reports READY.
fn spawn_shared(record: &mut Record, command: Command, fds: &[(RawFd, RawFd)], procs: Option<&File>, ready: &str, seconds: u64) -> Result<String> {
    let name = Path::new(command.get_program()).file_name().unwrap_or_default().to_string_lossy().into_owned();
    // The helper outlives this launcher, which never waits for it.
    match spawn(command, fds, procs, ready, seconds)?.and_then(|(child, line)| Some((Process::new(child.id())?, line))) {
        Some((process, line)) => {
            record.processes.push(process);
            Ok(line)
        }
        None => bail!("the {name} helper failed to start; see {}", paths::state().join("logs").display()),
    }
}

/// Creates the listening socket NAME in the directory open as DIRECTORY.
fn bind(directory: &File, name: &str) -> Result<UnixListener> {
    let old = rustix::process::umask(Mode::from_raw_mode(0o077));
    let listener = UnixListener::bind(short_path(directory, name));
    rustix::process::umask(old);
    listener.with_context(|| format!("cannot create the {name} socket"))
}

impl<'a> Helpers<'a> {
    pub fn new(session: &'a Session) -> Helpers<'a> {
        Helpers { session, sockets: Vec::new(), directory: None, shared: Vec::new() }
    }

    /// Starts the helpers; returns the variables that tell the application their sockets. With a
    /// DISPLAY, web views are reparented into the application's X11 windows; on Wayland (None)
    /// they get windows of their own.
    pub fn start(&mut self, display: Option<&str>) -> Result<BTreeMap<String, String>> {
        let profile = &self.session.profile;
        let webview = session::native_tool(profile, "webview_helper", "darling-native-webview");
        let auth = session::native_tool(profile, "auth_helper", "pomlet-auth-session");
        let keystore = session::native_tool(profile, "keystore_helper", "pomlet-keystore");
        let mut environment = BTreeMap::new();
        let sockets = self.session.runtime.shared_directory("/private/var/run/pomlet")?;
        let directory = sockets.join(std::process::id().to_string());
        let virtual_directory = format!("/private/var/run/pomlet/{}", std::process::id());
        private_directory(&sockets)?;
        private_directory(&directory)?;
        let socket_directory = File::open(&sockets)?;
        let session_directory = File::open(&directory)?;
        self.directory = Some((socket_directory.try_clone()?, session_directory.try_clone()?, std::process::id().to_string()));

        let runtime_bus = paths::runtime().join("bus");
        let desktop_bus = env::var("DBUS_SESSION_BUS_ADDRESS")
            .ok()
            .or_else(|| runtime_bus.exists().then(|| format!("unix:path={}", runtime_bus.display())));
        match desktop_bus.as_deref().and_then(bus::Address::parse) {
            Some(address) => {
                let listener = self.listen(&session_directory, "bus.sock")?;
                bus::serve(listener, address);
                let path = self.session.runtime.native_path(&format!("{virtual_directory}/bus.sock"))?;
                environment.insert("DBUS_SESSION_BUS_ADDRESS".into(), bus::path_address(&path.to_string_lossy()));
            }
            None => eprintln!("pomlet: no desktop session bus; applications have no global menu or notifications"),
        }

        if webview.is_none() && auth.is_none() && keystore.is_none() {
            eprintln!("pomlet: native helpers are not installed; sign-in is unavailable");
            return Ok(environment);
        }
        let procs = self.container_procs()?;
        let logs = paths::state().join("logs");
        fs::create_dir_all(&logs)?;

        let mut native: BTreeMap<String, String> = env::vars()
            .filter(|(key, _)| !matches!(key.as_str(), "WAYLAND_DISPLAY" | "WAYLAND_SOCKET" | "DBUS_SESSION_BUS_ADDRESS"))
            .collect();
        native.insert("GTK_A11Y".into(), "none".into());
        native.insert("GIO_USE_VFS".into(), "local".into());
        match display {
            Some(display) => {
                native.insert("DISPLAY".into(), display.into());
                native.insert("GDK_BACKEND".into(), "x11".into());
            }
            None => {
                native.insert("WAYLAND_DISPLAY".into(), env::var("WAYLAND_DISPLAY")?);
                native.insert("GDK_BACKEND".into(), "wayland".into());
            }
        }
        if keystore.is_none() {
            eprintln!("pomlet: the keychain-key helper is not installed; applications cannot keep their sign-in");
        }
        let shared = Shared { sockets: &sockets, directory: &socket_directory, native: &native, desktop_bus: desktop_bus.as_deref(), procs: procs.as_ref(), logs: &logs };
        if keystore.is_some() || auth.is_some() {
            let (lease, shared_environment) = shared::attach(&sockets, |record| shared.start(self.session, record, keystore, auth))?;
            self.shared.push(lease);
            environment.extend(shared_environment);
        }
        // Each display has an engine, which the sessions of the prefix on that display share.
        if let Some(webview) = webview {
            let shown_on = match display {
                Some(display) => format!("x11-{display}"),
                None => format!("wayland-{}", native["WAYLAND_DISPLAY"]),
            };
            let name: String = shown_on.chars().map(|c| if c.is_ascii_alphanumeric() || "._-".contains(c) { c } else { '_' }).collect();
            let engine = sockets.join(&name);
            private_directory(&engine)?;
            let engine_directory = File::open(&engine)?;
            let shared = Shared { sockets: &engine, directory: &engine_directory, ..shared };
            let virtual_engine = format!("/private/var/run/pomlet/{name}");
            let (lease, shared_environment) = shared::attach(&engine, |record| shared.start_webview(self.session, record, webview, &virtual_engine))?;
            self.shared.push(lease);
            environment.extend(shared_environment);
        }

        Ok(environment)
    }

    /// The container's cgroup.procs, when this user may move processes into it.
    fn container_procs(&self) -> Result<Option<File>> {
        let Runtime::Container(container) = &self.session.runtime else { return Ok(None) };
        let pid = container.info()?.state.pid;
        let cgroup = fs::read_to_string(format!("/proc/{pid}/cgroup"))?;
        let Some(group) = cgroup.lines().find_map(|line| line.strip_prefix("0::")) else { return Ok(None) };
        let procs = Path::new("/sys/fs/cgroup").join(group.trim_start_matches('/')).join("cgroup.procs");
        Ok(OpenOptions::new().write(true).custom_flags(libc::O_CLOEXEC).open(procs).ok())
    }

    fn listen(&mut self, directory: &File, name: &str) -> Result<UnixListener> {
        let listener = bind(directory, name)?;
        self.sockets.push((name.into(), fs::metadata(short_path(directory, name))?.ino()));
        Ok(listener)
    }

    pub fn alive(&mut self) -> bool {
        self.shared.iter().all(Lease::alive)
    }

    pub fn stop(&mut self) {
        if let Some((parent, directory, name)) = self.directory.take() {
            for (socket, inode) in self.sockets.drain(..) {
                let path = short_path(&directory, &socket);
                if fs::symlink_metadata(&path).is_ok_and(|metadata| metadata.ino() == inode) {
                    let _ = fs::remove_file(path);
                }
            }
            let _ = fs::remove_dir(short_path(&parent, &name));
        }
        // The last session to end stops the shared helpers.
        self.shared.clear();
    }
}

/// What starting the helpers that sessions share needs.
#[derive(Clone, Copy)]
struct Shared<'a> {
    /// The host path of the helpers' socket directory, and that directory open.
    sockets: &'a Path,
    directory: &'a File,
    native: &'a BTreeMap<String, String>,
    desktop_bus: Option<&'a str>,
    procs: Option<&'a File>,
    logs: &'a Path,
}

impl Shared<'_> {
    /// Starts the keychain-key helper and the sign-in broker of the prefix, and adds them to RECORD.
    fn start(&self, session: &Session, record: &mut Record, keystore: Option<PathBuf>, auth: Option<PathBuf>) -> Result<()> {
        // secd is started by launchd, so libaks finds this socket at a fixed path.
        if let Some(keystore) = keystore {
            let socket = short_path(self.directory, "keystore.sock");
            if UnixStream::connect(&socket).is_err() {
                let _ = fs::remove_file(&socket);
                let mut command = Command::new(keystore);
                command
                    .arg("--socket")
                    .arg(self.sockets.join("keystore.sock"))
                    .args(keybag_arguments(session)?)
                    .env_clear()
                    .envs(self.native)
                    .envs(self.desktop_bus.iter().map(|bus| ("DBUS_SESSION_BUS_ADDRESS", bus)))
                    .stderr(File::create(self.logs.join("keystore.log"))?);
                spawn_shared(record, command, &[], self.procs, "POMLET_KEYSTORE_READY", 15)?;
                record.files.push("keystore.sock".into());
            }
        }

        // The brokers of all prefixes queue for one name on the desktop bus and pass each other the
        // callbacks of their sessions, so without a desktop bus there is no sign-in helper.
        if let (Some(auth), Some(_)) = (auth, self.desktop_bus) {
            let _ = fs::remove_file(short_path(self.directory, "auth.sock"));
            let listener = bind(self.directory, "auth.sock")?;
            record.files.push("auth.sock".into());
            let mut command = Command::new(auth);
            command
                .arg("--serve")
                .env_clear()
                .envs(self.native)
                .envs(self.desktop_bus.iter().map(|bus| ("POMLET_AUTH_BUS_ADDRESS", bus)))
                .stderr(Stdio::null());
            spawn_shared(record, command, &[(3, listener.as_raw_fd())], self.procs, "POMLET_AUTH_SESSION_READY", 8)?;
            record.environment.insert("DARLING_AUTH_SESSION_SOCKET".into(), "/private/var/run/pomlet/auth.sock".into());
        }
        Ok(())
    }

    /// Starts a web view engine with its private bus, and adds them to RECORD; VIRTUAL_DIRECTORY
    /// is the path of the socket directory in the prefix.
    fn start_webview(&self, session: &Session, record: &mut Record, webview: PathBuf, virtual_directory: &str) -> Result<()> {
        let mut helper_environment = self.native.clone();
        if let Some(bus) = self.desktop_bus {
            helper_environment.insert("POMLET_WEBVIEW_CREDENTIAL_BUS_ADDRESS".into(), bus.into());
        }
        let modules = env::var_os("POMLET_GIO_MODULES").map(PathBuf::from).or_else(|| session.profile.native.gio_modules.clone());
        if let Some(modules) = modules {
            if !modules.is_dir() {
                bail!("the GLib module path {} is not a directory", modules.display());
            }
            helper_environment.insert("GIO_EXTRA_MODULES".into(), modules.to_string_lossy().into_owned());
        }
        let check = session::quiet(Command::new(&webview).arg("--check-runtime").env_clear().envs(&helper_environment)).status()?;
        if !check.success() {
            bail!("the native WebKit helper needs a working GLib TLS provider (glib-networking)");
        }
        helper_environment.insert("DBUS_SESSION_BUS_ADDRESS".into(), self.private_bus(record)?);

        let (data, lock) = webview_data(&paths::state())?;
        let _ = fs::remove_file(short_path(self.directory, "engine.sock"));
        let listener = bind(self.directory, "engine.sock")?;
        record.files.push("engine.sock".into());
        let mut command = Command::new(webview);
        command.arg("--serve").arg(&data).env_clear().envs(&helper_environment).stderr(Stdio::null());
        spawn_shared(record, command, &[(3, listener.as_raw_fd()), (4, lock.as_raw_fd())], self.procs, "NATIVE_WEBVIEW_ENGINE_READY", 10)?;
        record.environment.insert("DARLING_WEBVIEW_SOCKET".into(), format!("{virtual_directory}/engine.sock"));
        Ok(())
    }

    /// A private session bus for the WebKit helper, so its services stay apart from the desktop's.
    fn private_bus(&self, record: &mut Record) -> Result<String> {
        let config = self.sockets.join("webview-bus.conf");
        fs::write(&config, BUS_CONFIG)?;
        record.files.push("webview-bus.conf".into());
        let mut command = Command::new("dbus-daemon");
        command
            .arg("--nofork")
            .arg("--print-address=1")
            .arg(format!("--config-file={}", config.display()))
            .env_clear()
            .envs(self.native)
            .stderr(Stdio::null());
        spawn_shared(record, command, &[], self.procs, "", 10)
    }
}

/// The first web view data directory that no running engine holds, with its lock: `webview`, then
/// `webview-2` and so on. Engines of other prefixes or displays thus never share data, and the
/// first one keeps the data of earlier sessions.
fn webview_data(state: &Path) -> Result<(PathBuf, OwnedFd)> {
    let mut index = 1;
    loop {
        let data = state.join(if index == 1 { "webview".into() } else { format!("webview-{index}") });
        fs::DirBuilder::new().recursive(true).mode(0o700).create(&data)?;
        let metadata = fs::symlink_metadata(&data)?;
        if !metadata.is_dir() || metadata.uid() != rustix::process::getuid().as_raw() || metadata.mode() & 0o077 != 0 {
            bail!("{} must be a private directory owned by this user", data.display());
        }
        // The engine keeps this lock while it runs.
        let lock: OwnedFd = OpenOptions::new()
            .read(true)
            .write(true)
            .create(true)
            .mode(0o600)
            .custom_flags(libc::O_NOFOLLOW | libc::O_CLOEXEC)
            .open(data.join("host.lock"))?
            .into();
        match flock(&lock, FlockOperation::NonBlockingLockExclusive) {
            Ok(()) => return Ok((data, lock)),
            Err(rustix::io::Errno::WOULDBLOCK) => index += 1,
            Err(error) => return Err(error.into()),
        }
    }
}

/// The keybag ID of the host prefix PREFIX: its keychain path flattened to a file name.
pub fn host_keybag(profile: &Profile, prefix: &Path) -> String {
    profile
        .keychain_path(prefix)
        .to_string_lossy()
        .trim_start_matches('/')
        .chars()
        .map(|c| if c.is_ascii_alphanumeric() || "._-".contains(c) { c } else { '_' })
        .collect()
}

/// The keychain database lives in the prefix, so its keybag follows the prefix volume.
pub fn keybag_arguments(session: &Session) -> Result<Vec<String>> {
    let keybag = match &session.runtime {
        Runtime::Container(container) => container
            .info()?
            .mounts
            .into_iter()
            .find(|mount| mount.destination == Path::new("/prefix"))
            .and_then(|mount| mount.name)
            .unwrap_or_else(|| container.name.clone()),
        Runtime::Host(host) => host_keybag(&session.profile, &host.prefix),
    };
    Ok(vec![
        "--keybag".into(),
        keybag,
        "--state-directory".into(),
        paths::state().join("keystore").to_string_lossy().into_owned(),
    ])
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn engines_running_at_once_get_data_of_their_own() {
        let state = env::temp_dir().join(format!("pomlet-helper-test-{}", std::process::id()));
        let _ = fs::remove_dir_all(&state);
        let engines: Vec<_> = (0..3).map(|_| webview_data(&state).unwrap()).collect();
        let names: Vec<_> = engines.iter().map(|(data, _)| data.file_name().unwrap().to_owned()).collect();
        assert_eq!(names, ["webview", "webview-2", "webview-3"]);

        drop(engines);
        assert_eq!(webview_data(&state).unwrap().0, state.join("webview"));
        fs::remove_dir_all(state).unwrap();
    }
}
