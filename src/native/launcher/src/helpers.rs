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
use crate::session::{self, Session};

const BUS_CONFIG: &str = r#"<busconfig><type>session</type><listen>unix:tmpdir=/tmp</listen><policy context="default"><allow own="*"/><allow send_destination="*"/><allow receive_sender="*"/></policy></busconfig>"#;

pub struct Helpers<'a> {
    session: &'a Session,
    children: Vec<Child>,
    sockets: Vec<(PathBuf, u64)>,
    files: Vec<PathBuf>,
    directory: Option<PathBuf>,
    lock: Option<OwnedFd>,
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

impl<'a> Helpers<'a> {
    pub fn new(session: &'a Session) -> Helpers<'a> {
        Helpers { session, children: Vec::new(), sockets: Vec::new(), files: Vec::new(), directory: None, lock: None }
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
        self.directory = Some(directory.clone());
        let socket_directory = File::open(&sockets)?;
        let session_directory = File::open(&directory)?;

        let runtime_bus = paths::runtime().join("bus");
        let desktop_bus = env::var("DBUS_SESSION_BUS_ADDRESS")
            .ok()
            .or_else(|| runtime_bus.exists().then(|| format!("unix:path={}", runtime_bus.display())));
        match desktop_bus.as_deref().and_then(bus::Address::parse) {
            Some(address) => {
                let listener = self.listen(&session_directory, &directory, "bus.sock")?;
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
        match keystore {
            Some(keystore) => {
                // secd is started by launchd, so libaks finds this socket at a fixed path; a second
                // application shares the helper of the first.
                let shared = short_path(&socket_directory, "keystore.sock");
                if UnixStream::connect(&shared).is_err() {
                    let _ = fs::remove_file(&shared);
                    let mut command = Command::new(keystore);
                    command
                        .arg("--socket")
                        .arg(sockets.join("keystore.sock"))
                        .args(keybag_arguments(self.session)?)
                        .env_clear()
                        .envs(&native)
                        .envs(desktop_bus.iter().map(|bus| ("DBUS_SESSION_BUS_ADDRESS", bus)))
                        .stderr(File::create(logs.join("keystore.log"))?);
                    self.spawn_ready(command, &[], procs.as_ref(), "POMLET_KEYSTORE_READY", 15)?;
                }
            }
            None => eprintln!("pomlet: the keychain-key helper is not installed; applications cannot keep their sign-in"),
        }

        if let Some(webview) = webview {
            let mut helper_environment = native.clone();
            if let Some(bus) = &desktop_bus {
                helper_environment.insert("POMLET_WEBVIEW_CREDENTIAL_BUS_ADDRESS".into(), bus.clone());
            }
            let modules = env::var_os("POMLET_GIO_MODULES").map(PathBuf::from).or_else(|| profile.native.gio_modules.clone());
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
            helper_environment.insert("DBUS_SESSION_BUS_ADDRESS".into(), self.private_bus(&native, procs.as_ref())?);

            let data = paths::state().join("webview");
            fs::DirBuilder::new().recursive(true).mode(0o700).create(&data)?;
            let metadata = fs::symlink_metadata(&data)?;
            if !metadata.is_dir() || metadata.uid() != rustix::process::getuid().as_raw() || metadata.mode() & 0o077 != 0 {
                bail!("{} must be a private directory owned by this user", data.display());
            }
            let lock: OwnedFd = OpenOptions::new()
                .read(true)
                .write(true)
                .create(true)
                .mode(0o600)
                .custom_flags(libc::O_NOFOLLOW | libc::O_CLOEXEC)
                .open(data.join("host.lock"))?
                .into();
            if flock(&lock, FlockOperation::NonBlockingLockExclusive).is_err() {
                bail!("another Pomlet session uses the web view data in {}", data.display());
            }
            let listener = self.listen(&session_directory, &directory, "engine.sock")?;
            let mut command = Command::new(webview);
            command.arg("--serve").arg(&data).env_clear().envs(&helper_environment).stderr(Stdio::null());
            self.spawn_ready(
                command,
                &[(3, listener.as_raw_fd()), (4, lock.as_raw_fd())],
                procs.as_ref(),
                "NATIVE_WEBVIEW_ENGINE_READY",
                10,
            )?;
            self.lock = Some(lock);
            environment.insert("DARLING_WEBVIEW_SOCKET".into(), format!("{virtual_directory}/engine.sock"));
        }

        if let Some(auth) = auth {
            let listener = self.listen(&session_directory, &directory, "auth.sock")?;
            let mut command = Command::new(auth);
            command
                .arg("--serve")
                .env_clear()
                .envs(&native)
                .envs(desktop_bus.iter().map(|bus| ("POMLET_AUTH_BUS_ADDRESS", bus)))
                .stderr(Stdio::null());
            self.spawn_ready(command, &[(3, listener.as_raw_fd())], procs.as_ref(), "POMLET_AUTH_SESSION_READY", 8)?;
            environment.insert("DARLING_AUTH_SESSION_SOCKET".into(), format!("{virtual_directory}/auth.sock"));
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

    fn listen(&mut self, directory: &File, host_directory: &Path, name: &str) -> Result<UnixListener> {
        let old = rustix::process::umask(Mode::from_raw_mode(0o077));
        let listener = UnixListener::bind(short_path(directory, name));
        rustix::process::umask(old);
        let listener = listener.with_context(|| format!("cannot create the {name} socket"))?;
        let path = host_directory.join(name);
        self.sockets.push((path.clone(), fs::metadata(&path)?.ino()));
        Ok(listener)
    }

    /// A private session bus for the WebKit helper, so its services stay apart from the desktop's.
    fn private_bus(&mut self, environment: &BTreeMap<String, String>, procs: Option<&File>) -> Result<String> {
        let config = paths::runtime().join(format!("pomlet-bus-{}.conf", std::process::id()));
        fs::write(&config, BUS_CONFIG)?;
        self.files.push(config.clone());
        let mut command = Command::new("dbus-daemon");
        command
            .arg("--nofork")
            .arg("--print-address=1")
            .arg(format!("--config-file={}", config.display()))
            .env_clear()
            .envs(environment)
            .stderr(Stdio::null());
        self.spawn_ready(command, &[], procs, "", 10)
    }

    /// Spawns a helper in its own session with FDS at the given numbers and waits for its first
    /// line: READY, or any line when READY is empty. Returns that line.
    fn spawn_ready(&mut self, mut command: Command, fds: &[(RawFd, RawFd)], procs: Option<&File>, ready: &str, seconds: u64) -> Result<String> {
        let name = Path::new(command.get_program()).file_name().unwrap_or_default().to_string_lossy().into_owned();
        // Sources are duplicated above the targets first, so no dup2 overwrites a later source.
        let sources: Vec<(RawFd, OwnedFd)> = fds
            .iter()
            .map(|&(target, source)| {
                let borrowed = unsafe { std::os::fd::BorrowedFd::borrow_raw(source) };
                Ok((target, rustix::io::fcntl_dupfd_cloexec(borrowed, 10)?))
            })
            .collect::<Result<_>>()?;
        let raw: Vec<(RawFd, RawFd)> = sources.iter().map(|(target, fd)| (*target, fd.as_raw_fd())).collect();
        let procs = procs.map(|file| file.as_raw_fd());
        command.stdin(Stdio::null()).stdout(Stdio::piped());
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
        self.children.push(child);
        match line {
            Some(line) if ready.is_empty() && !line.is_empty() => Ok(line),
            Some(line) if !ready.is_empty() && line == ready => Ok(line),
            _ => bail!("the {name} helper failed to start; see {}", paths::state().join("logs").display()),
        }
    }

    pub fn alive(&mut self) -> bool {
        self.children.iter_mut().all(|child| matches!(child.try_wait(), Ok(None)))
    }

    pub fn stop(&mut self) {
        for child in &mut self.children {
            if matches!(child.try_wait(), Ok(None)) {
                unsafe { libc::kill(-(child.id() as i32), libc::SIGTERM) };
            }
        }
        let deadline = Instant::now() + Duration::from_secs(6);
        for child in &mut self.children {
            while matches!(child.try_wait(), Ok(None)) && Instant::now() < deadline {
                sleep(Duration::from_millis(50));
            }
            if matches!(child.try_wait(), Ok(None)) {
                unsafe { libc::kill(-(child.id() as i32), libc::SIGKILL) };
                let _ = child.wait();
            }
        }
        self.children.clear();
        for (path, inode) in self.sockets.drain(..) {
            if fs::symlink_metadata(&path).is_ok_and(|metadata| metadata.ino() == inode) {
                let _ = fs::remove_file(path);
            }
        }
        for file in self.files.drain(..) {
            let _ = fs::remove_file(file);
        }
        if let Some(directory) = self.directory.take() {
            let _ = fs::remove_dir(directory);
        }
        self.lock = None;
    }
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
        // A keybag ID is a file name, so a host prefix's path is flattened.
        Runtime::Host(host) => host
            .prefix
            .to_string_lossy()
            .trim_start_matches('/')
            .chars()
            .map(|c| if c.is_ascii_alphanumeric() || "._-".contains(c) { c } else { '_' })
            .collect(),
    };
    Ok(vec![
        "--keybag".into(),
        keybag,
        "--state-directory".into(),
        paths::state().join("keystore").to_string_lossy().into_owned(),
    ])
}
