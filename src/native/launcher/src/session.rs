//! Starting, finding and stopping applications in the container.

use std::collections::BTreeMap;
use std::env;
use std::ffi::OsStr;
use std::fs;
use std::io::Read;
use std::os::unix::process::CommandExt;
use std::os::fd::{AsFd, OwnedFd};
use std::path::{Path, PathBuf};
use std::process::{Command, ExitCode, Stdio};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;
use std::thread::sleep;
use std::time::{Duration, Instant};

use anyhow::{bail, Context, Result};
use rustix::event::{poll, PollFd, PollFlags, Timespec};
use rustix::process::{pidfd_open, pidfd_send_signal, Pid, PidfdFlags, Signal};
use serde_json::json;
use url::Url;

use crate::apps::{self, Bundle};
use crate::container::{self, Container, Host, Runtime};
use crate::desktop;
use crate::helpers::Helpers;
use crate::keychain;
use crate::paths;
use crate::profile::Profile;

/// Only loader messages go here; application output may contain account data.
const LAUNCH_ERRORS: &str = "/private/tmp/pomlet-launch.log";

pub const NOTHING_INSTALLED: &str = "nothing is installed; install an application with `pomlet install PACKAGE`";

pub struct Session {
    pub profile: Profile,
    pub runtime: Runtime,
}

#[derive(Clone, Copy, PartialEq)]
pub struct Target {
    pub pid: i32,
    /// The start time from /proc, so a reused PID is not mistaken for the application.
    pub started: u64,
}

impl Session {
    pub fn load(path: &Path) -> Result<Session> {
        let profile = Profile::load(path)?;
        let runtime = match &profile.runtime.prefix {
            Some(prefix) => Runtime::Host(Host { darling: host_darling(&profile), prefix: prefix.clone(), mode: profile.runtime.mode }),
            None => Runtime::Container(Container { name: profile.runtime.container.clone() }),
        };
        Ok(Session { profile, runtime })
    }

    /// The name that keys the keychain state: the container, or the host prefix's keychain path.
    pub fn keychain_name(&self) -> String {
        match &self.runtime {
            Runtime::Container(container) => container.name.clone(),
            Runtime::Host(host) => self.profile.keychain_path(&host.prefix).display().to_string(),
        }
    }

    pub fn prefix(&self) -> Result<PathBuf> {
        self.runtime.prefix()
    }

    /// Whether the host's prefix does not exist yet. Only `pomlet install` creates it; other
    /// commands report that nothing is installed rather than start Darling and create it.
    pub fn nothing_installed(&self) -> bool {
        matches!(&self.runtime, Runtime::Host(host) if !host.prefix.exists())
    }

    /// The application process in this runtime, found by its executable path in argv[0].
    pub fn current(&self, bundle: &Bundle) -> Result<Option<Target>> {
        let Some(group) = self.runtime.group()? else { return Ok(None) };
        let executable = bundle.executable_path();
        let mut found = None;
        for entry in fs::read_dir("/proc")?.flatten() {
            let Ok(pid) = entry.file_name().to_string_lossy().parse::<i32>() else { continue };
            if argv0(pid).as_deref() != Some(executable.as_str()) || !group.contains(pid) {
                continue;
            }
            if found.is_some() {
                bail!("several {} processes are running; refusing an ambiguous target", bundle.name);
            }
            found = Some(Target { pid, started: start_time(pid)? });
        }
        Ok(found)
    }

    fn apps_running(&self) -> Result<bool> {
        for bundle in &apps::installed(&self.prefix()?) {
            if self.current(bundle)?.is_some() {
                return Ok(true);
            }
        }
        Ok(false)
    }

    /// Darling keeps its server and daemons until `darling shutdown`, so a host
    /// runtime stops with its last application.
    fn stop_unused(&self) -> Result<()> {
        let Runtime::Host(host) = &self.runtime else { return Ok(()) };
        let _lock = launch_lock()?;
        if host.running() && !self.apps_running()? {
            host.shutdown()?;
        }
        Ok(())
    }

    /// The user whose bootstrap applications run in, through `launchctl asuser`, which only root may
    /// use. Without namespaces Darling runs as this user, launchd too, and its bootstrap is already
    /// this user's.
    pub fn user_bootstrap_uid(&self) -> Result<Option<u32>> {
        if !self.profile.applications.user_bootstrap {
            return Ok(None);
        }
        let id = |flag: &str| container::output(self.runtime.darling(["/usr/bin/id", flag]).stdin(Stdio::null()));
        let effective = id("-u")?.trim().to_owned();
        if id("-ru")?.trim() != effective {
            bail!("user bootstrap requires matching real and effective users in Darling");
        }
        Ok((effective == "0").then_some(0))
    }

    pub fn launch(&self, bundle: &Bundle, document: Option<&str>, environment: &BTreeMap<String, String>) -> Result<Target> {
        let bootstrap = self.user_bootstrap_uid()?;
        let mut arguments: Vec<String> = Vec::new();
        if let Some(uid) = bootstrap {
            arguments.extend(["/bin/launchctl".into(), "asuser".into(), uid.to_string()]);
        }
        arguments.extend([
            "/bin/bash".into(),
            "-c".into(),
            // Keep the app's stderr so a crash leaves its reason in the prefix.
            format!("ulimit -c 0 || exit; exec \"$@\" 2> {LAUNCH_ERRORS}"),
            "pomlet-launch".into(),
            "/usr/bin/env".into(),
        ]);
        arguments.extend(environment.iter().map(|(key, value)| format!("{key}={value}")));
        arguments.push(bundle.executable_path());
        arguments.extend(document.map(str::to_owned));

        keychain::prepare(self, environment, bootstrap)?;
        let mut process = self
            .runtime
            .darling(&arguments)
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .process_group(0)
            .spawn()?;
        let deadline = Instant::now() + Duration::from_secs(45);
        while Instant::now() < deadline {
            if let Some(target) = self.current(bundle)? {
                return Ok(target);
            }
            if let Some(status) = process.try_wait()? {
                sleep(Duration::from_millis(500));
                if let Some(target) = self.current(bundle)? {
                    return Ok(target);
                }
                let log = self.prefix()?.join(LAUNCH_ERRORS.trim_start_matches('/'));
                let errors = fs::read_to_string(log).unwrap_or_default();
                let tail = errors.trim().lines().rev().take(20).collect::<Vec<_>>().into_iter().rev().collect::<Vec<_>>().join("\n");
                bail!("{} exited at launch with {status}{}", bundle.name, if tail.is_empty() { String::new() } else { format!(":\n{tail}") });
            }
            sleep(Duration::from_millis(250));
        }
        bail!("{} did not start within 45 seconds", bundle.name)
    }

    /// Hand a document to the running application through Launch Services.
    fn open_document(&self, bundle: &Bundle, document: &str) -> Result<()> {
        container::run(self.runtime.darling(["/usr/bin/open", "-a", &bundle.path, document]).stdout(Stdio::null()))
    }

    /// The container path of the compositor socket, or None when the application uses X11.
    fn share_wayland(&self) -> Result<Option<String>> {
        let Some(name) = env::var_os("WAYLAND_DISPLAY") else { return Ok(None) };
        if env::var("DARLING_APPKIT_BACKEND").is_ok_and(|backend| backend.eq_ignore_ascii_case("x11")) {
            return Ok(None);
        }
        let socket = Path::new(&name);
        let socket = if socket.is_absolute() { socket.to_owned() } else { paths::runtime().join(socket) };
        let container = match &self.runtime {
            Runtime::Host(_) => return Ok(Some(socket.to_string_lossy().into_owned())),
            Runtime::Container(container) => container,
        };
        if !container.info()?.mounts.iter().any(|m| m.destination == Path::new(paths::SOCKET_MOUNT)) {
            eprintln!("pomlet: the container predates Wayland support, so applications use X11; recreate it with `pomlet setup --container`");
            return Ok(None);
        }
        match share_socket(&socket, "wayland-0") {
            Ok(path) => Ok(Some(path)),
            Err(error) => {
                eprintln!("pomlet: cannot share the Wayland socket ({error}), so applications use X11");
                Ok(None)
            }
        }
    }

    /// The PULSE_SERVER that reaches the host sound server from the container, or None when the
    /// runtime sees the host's own socket or there is no local sound server.
    fn share_pulse(&self) -> Result<Option<String>> {
        let Runtime::Container(container) = &self.runtime else { return Ok(None) };
        let Some(socket) = paths::pulse_socket() else { return Ok(None) };
        if !container.info()?.mounts.iter().any(|m| m.destination == Path::new(paths::SOCKET_MOUNT)) {
            return Ok(None);
        }
        match share_socket(&socket, "pulse-native") {
            Ok(path) => Ok(Some(format!("unix:{path}"))),
            Err(error) => {
                eprintln!("pomlet: cannot share the sound server socket ({error}), so applications have no sound");
                Ok(None)
            }
        }
    }
}

/// Links SOCKET into the socket share as NAME and returns its container path. The link is staged
/// and renamed so that an application starting meanwhile never sees NAME missing.
fn share_socket(socket: &Path, name: &str) -> std::io::Result<String> {
    let share = paths::socket_share();
    let staged = share.join(format!(".{name}-{}", std::process::id()));
    let _ = fs::remove_file(&staged);
    if let Err(error) = fs::hard_link(socket, &staged).and_then(|()| fs::rename(&staged, share.join(name))) {
        let _ = fs::remove_file(&staged);
        return Err(error);
    }

    // Renaming onto another link of the same socket succeeds without removing the staged link.
    let _ = fs::remove_file(&staged);
    Ok(format!("{}/{name}", paths::SOCKET_MOUNT))
}

fn argv0(pid: i32) -> Option<String> {
    // Only argv[0] is read, never document names or other arguments.
    let mut file = fs::File::open(format!("/proc/{pid}/cmdline")).ok()?;
    let mut buffer = [0u8; 4096];
    let length = file.read(&mut buffer).ok()?;
    let first = buffer[..length].split(|&b| b == 0).next()?;
    String::from_utf8(first.to_vec()).ok()
}

fn start_time(pid: i32) -> Result<u64> {
    // starttime is field 22; comm may contain spaces and parentheses.
    let stat = fs::read_to_string(format!("/proc/{pid}/stat"))?;
    let fields = stat.rsplit_once(')').context("malformed /proc stat")?.1;
    Ok(fields.split_whitespace().nth(19).context("malformed /proc stat")?.parse()?)
}

fn pidfd(target: Target) -> Result<OwnedFd> {
    let fd = pidfd_open(Pid::from_raw(target.pid).context("invalid pid")?, PidfdFlags::empty())?;
    if start_time(target.pid).ok() != Some(target.started) {
        bail!("the application exited during the operation");
    }
    Ok(fd)
}

/// Waits until the process exits or the timeout passes; true if it exited.
fn wait_exit(fd: &OwnedFd, timeout: Duration) -> Result<bool> {
    let mut fds = [PollFd::new(fd, PollFlags::IN)];
    let timeout = Timespec { tv_sec: timeout.as_secs() as i64, tv_nsec: timeout.subsec_nanos() as i64 };
    match poll(&mut fds, Some(&timeout)) {
        Ok(ready) => Ok(ready > 0),
        Err(rustix::io::Errno::INTR) => Ok(false),
        Err(error) => Err(error.into()),
    }
}

/// Asks the process to quit and kills it if it is still running after GRACE, as a hung
/// application ignores SIGTERM; true if it had to be killed.
fn terminate(fd: &OwnedFd, grace: Duration) -> Result<bool> {
    pidfd_send_signal(fd.as_fd(), Signal::TERM)?;
    if wait_exit(fd, grace)? {
        return Ok(false);
    }

    pidfd_send_signal(fd.as_fd(), Signal::KILL)?;
    wait_exit(fd, Duration::from_secs(5))?;
    Ok(true)
}

/// What `pomlet open` opens: a host file, or a URL for an application's scheme.
pub enum Opened {
    File(PathBuf),
    /// The URL as given, since applications parse their own schemes; and its scheme, lowercase.
    Url(String, String),
}

impl Opened {
    /// Existing paths and file: URLs are files; other absolute URLs are URLs.
    pub fn parse(argument: &OsStr) -> Opened {
        let path = Path::new(argument);
        if path.exists() {
            return Opened::File(path.to_owned());
        }
        match argument.to_str().map(|text| (text, Url::parse(text))) {
            Some((_, Ok(url))) if url.scheme() == "file" => Opened::File(url.to_file_path().unwrap_or_else(|()| path.to_owned())),
            Some((text, Ok(url))) => Opened::Url(text.to_owned(), url.scheme().to_owned()),
            _ => Opened::File(path.to_owned()),
        }
    }
}

fn choose(session: &Session, app: Option<&str>, target: Option<&Opened>) -> Result<Bundle> {
    let prefix = session.prefix()?;
    match (app, target) {
        (Some(app), _) => apps::find(&prefix, app),
        (None, Some(Opened::File(document))) => apps::for_document(&prefix, document),
        (None, Some(Opened::Url(_, scheme))) => apps::for_scheme(&prefix, scheme),
        (None, None) => {
            let mut bundles: Vec<Bundle> = apps::installed(&prefix).into_iter().filter(|bundle| !bundle.is_runtime()).collect();
            bundles.dedup_by(|a, b| a.identifier == b.identifier);
            match bundles.len() {
                1 => Ok(bundles.remove(0)),
                0 => bail!("no application is installed; run `pomlet install PKG`"),
                _ => bail!("pass --app with one of: {}", bundles.iter().map(|bundle| bundle.name.as_str()).collect::<Vec<_>>().join(", ")),
            }
        }
    }
}

pub fn open(profile: &Path, app: Option<&str>, opened: Option<&Opened>) -> Result<ExitCode> {
    let session = Session::load(profile)?;
    if session.nothing_installed() {
        bail!("{NOTHING_INSTALLED}");
    }
    let lock = launch_lock()?;
    if let Runtime::Host(host) = &session.runtime {
        if host.server_outdated() {
            if session.apps_running()? {
                bail!("Pomlet was updated while applications of the previous version still run; quit them and open again");
            }
            host.shutdown()?;
        }
    }
    session.runtime.start()?;
    desktop::sync_if_stale(&session.prefix()?);
    let bundle = choose(&session, app, opened)?;
    let (document, url) = match opened {
        Some(Opened::File(file)) => (Some(session.runtime.darling_path(file)?), None),
        Some(Opened::Url(url, _)) => (None, Some(url.as_str())),
        None => (None, None),
    };
    if session.current(&bundle)?.is_some() {
        match document.as_deref().or(url) {
            Some(item) => session.open_document(&bundle, item)?,
            None => container::run(session.runtime.darling(["/usr/bin/open", "-a", &bundle.path]).stdout(Stdio::null()))?,
        }
        return Ok(ExitCode::SUCCESS);
    }

    let mut environment = session.profile.runtime.environment.clone();
    environment.remove("WAYLAND_DISPLAY");
    environment.remove("DISPLAY");
    let display = env::var("DISPLAY").ok().filter(|d| !d.is_empty());
    let wayland = session.share_wayland()?;
    if display.is_none() && wayland.is_none() {
        bail!("neither WAYLAND_DISPLAY nor DISPLAY is set; applications need a Wayland compositor or an X11 display");
    }
    if let Some(wayland) = &wayland {
        environment.insert("WAYLAND_DISPLAY".into(), wayland.clone());
    }
    if let Some(display) = &display {
        environment.insert("DISPLAY".into(), display.clone());
    }
    // A sound server the profile names is the user's choice.
    if !environment.contains_key("PULSE_SERVER") {
        if let Some(pulse) = session.share_pulse()? {
            environment.insert("PULSE_SERVER".into(), pulse);
        }
    }

    let stopping = Arc::new(AtomicBool::new(false));
    for signal in [signal_hook::consts::SIGTERM, signal_hook::consts::SIGINT, signal_hook::consts::SIGHUP] {
        signal_hook::flag::register(signal, Arc::clone(&stopping))?;
    }
    let mut helpers = Helpers::new(&session);
    let result = (|| -> Result<()> {
        environment.extend(helpers.start(if wayland.is_some() { None } else { display.as_deref() })?);
        let target = session.launch(&bundle, document.as_deref(), &environment)?;
        drop(lock);
        println!("pomlet: {} is running (pid {})", bundle.name, target.pid);
        // URLs reach a running application as kAEGetURL events, not as arguments.
        if let Some(url) = url {
            if let Err(error) = session.open_document(&bundle, url) {
                eprintln!("pomlet: {} did not get the URL: {error:#}", bundle.name);
            }
        }
        let process = pidfd(target)?;
        let mut warned = false;
        while !stopping.load(Ordering::Relaxed) && !wait_exit(&process, Duration::from_secs(1))? {
            if !warned && !helpers.alive() {
                eprintln!("pomlet: a native helper exited; sign-in is unavailable until {} restarts", bundle.name);
                warned = true;
            }
        }
        if stopping.load(Ordering::Relaxed) && session.current(&bundle)? == Some(target) {
            if terminate(&process, Duration::from_secs(10))? {
                eprintln!("pomlet: {} did not quit and was killed", bundle.name);
            }
        }
        Ok(())
    })();
    helpers.stop();
    if let Err(error) = session.stop_unused() {
        eprintln!("pomlet: Darling keeps running: {error:#}");
    }
    result.map(|()| ExitCode::SUCCESS)
}

/// Held from starting the runtime until an application runs in it, and while
/// stopping an unused runtime, so that one launcher does not stop the runtime another is starting.
fn launch_lock() -> Result<fs::File> {
    fs::create_dir_all(paths::state())?;
    let file = fs::OpenOptions::new().create(true).truncate(false).write(true).open(paths::state().join("launch.lock"))?;
    rustix::fs::flock(&file, rustix::fs::FlockOperation::LockExclusive)?;
    Ok(file)
}

pub fn stop(profile: &Path, app: Option<&str>) -> Result<ExitCode> {
    let session = Session::load(profile)?;
    if session.nothing_installed() {
        println!("pomlet: no application is running");
        return Ok(ExitCode::SUCCESS);
    }
    let prefix = session.prefix()?;
    let bundles = match app {
        Some(app) => vec![apps::find(&prefix, app)?],
        None => apps::installed(&prefix),
    };
    let mut stopped = false;
    for bundle in bundles {
        let Some(target) = session.current(&bundle)? else { continue };
        let process = pidfd(target)?;
        if terminate(&process, Duration::from_secs(15))? {
            println!("pomlet: {} did not quit within 15 seconds and was killed", bundle.name);
        } else {
            println!("pomlet: {} stopped", bundle.name);
        }
        stopped = true;
    }
    if !stopped {
        println!("pomlet: no application is running");
    }
    Ok(ExitCode::SUCCESS)
}

/// Deletes an application's bundle from the prefix, and its desktop entries with it.
pub fn remove(profile: &Path, app: &str) -> Result<ExitCode> {
    let session = Session::load(profile)?;
    if session.nothing_installed() {
        bail!("{NOTHING_INSTALLED}");
    }
    session.runtime.start()?;
    let prefix = session.prefix()?;
    let bundle = apps::find(&prefix, app)?;
    if bundle.is_runtime() {
        bail!("{} comes with Darling and cannot be removed", bundle.name);
    }
    if session.current(&bundle)?.is_some() {
        bail!("{} is running; quit it first", bundle.name);
    }

    container::run(session.runtime.darling(["/bin/rm", "-rf", "--", &bundle.path]).stdin(Stdio::null()))?;
    desktop::sync(&prefix)?;
    println!("pomlet: removed {}", bundle.name);
    Ok(ExitCode::SUCCESS)
}

pub fn list(profile: &Path) -> Result<ExitCode> {
    let session = Session::load(profile)?;
    if session.nothing_installed() {
        eprintln!("pomlet: {NOTHING_INSTALLED}");
        println!("[]");
        return Ok(ExitCode::SUCCESS);
    }
    let prefix = session.prefix()?;
    desktop::sync_if_stale(&prefix);
    let applications: Vec<_> = apps::installed(&prefix)
        .iter()
        .map(|bundle| {
            json!({
                "identifier": bundle.identifier,
                "name": bundle.name,
                "version": bundle.version,
                "path": bundle.path,
            })
        })
        .collect();
    println!("{}", serde_json::to_string_pretty(&applications)?);
    Ok(ExitCode::SUCCESS)
}

pub fn status(profile: &Path) -> Result<ExitCode> {
    let session = Session::load(profile)?;
    // Status reports a stopped Darling as such; it does not start it to look inside.
    let prefix = session.runtime.running_prefix()?;
    let running = prefix.is_some();
    let mut applications = Vec::new();
    if let Some(prefix) = prefix {
        for bundle in apps::installed(&prefix) {
            if let Some(target) = session.current(&bundle)? {
                applications.push(json!({
                    "identifier": bundle.identifier,
                    "name": bundle.name,
                    "pid": target.pid,
                }));
            }
        }
    }
    let report = match &session.runtime {
        Runtime::Container(container) => {
            let info = container.info()?;
            json!({
                "container": container.name,
                "container_running": running,
                "cpu_limit": info.host_config.nano_cpus as f64 / 1e9,
                "memory_gib": info.host_config.memory as f64 / (1u64 << 30) as f64,
                "applications": applications,
            })
        }
        Runtime::Host(host) => json!({
            "prefix": host.prefix,
            "darling_running": running,
            "applications": applications,
        }),
    };
    println!("{}", serde_json::to_string_pretty(&report)?);
    Ok(ExitCode::SUCCESS)
}

pub fn native_tool(profile: &Profile, setting: &str, name: &str) -> Option<PathBuf> {
    let configured = env::var_os(format!("POMLET_{}", setting.to_ascii_uppercase())).map(PathBuf::from).or_else(|| {
        match setting {
            "webview_helper" => profile.native.webview_helper.clone(),
            "auth_helper" => profile.native.auth_helper.clone(),
            "keystore_helper" => profile.native.keystore_helper.clone(),
            _ => None,
        }
    });
    if let Some(path) = configured {
        return Some(path).filter(|path| path.exists());
    }

    // Packages install helpers that other programs start as well, such as D-Bus services, beside this program.
    let beside = env::current_exe().ok().and_then(|exe| exe.parent().map(|bin| bin.join(name)));
    [Some(paths::libexec().join(name)), beside].into_iter().flatten().find(|path| path.exists())
}

pub fn find_command(name: &str) -> Option<PathBuf> {
    env::split_paths(&env::var_os("PATH")?).map(|directory| directory.join(name)).find(|path| path.is_file())
}

pub fn command_exists(name: &str) -> bool {
    find_command(name).is_some()
}

/// The host's `darling`: the profile's, or the one on PATH.
pub fn host_darling(profile: &Profile) -> PathBuf {
    profile.runtime.darling.clone().unwrap_or_else(|| PathBuf::from("darling"))
}

pub fn quiet(command: &mut Command) -> &mut Command {
    command.stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn files_and_urls_are_told_apart() {
        let parse = |text: &str| Opened::parse(OsStr::new(text));
        assert!(matches!(parse("x-doc:open|u|x"), Opened::Url(url, scheme) if url == "x-doc:open|u|x" && scheme == "x-doc"));
        assert!(matches!(parse("file:///tmp/a%20b.docx"), Opened::File(path) if path == Path::new("/tmp/a b.docx")));
        assert!(matches!(parse("missing.docx"), Opened::File(path) if path == Path::new("missing.docx")));
        assert!(matches!(parse("/"), Opened::File(_)));
    }

    #[test]
    fn shared_sockets_replace_earlier_links_under_their_name() {
        let root = env::temp_dir().join(format!("pomlet-session-test-{}", std::process::id()));
        let _environment = paths::tests::Environment::new(&root, &[("XDG_RUNTIME_DIR", root.to_str().unwrap())]);
        fs::create_dir_all(paths::socket_share()).unwrap();
        let first = std::os::unix::net::UnixListener::bind(root.join("first")).unwrap();
        let second = std::os::unix::net::UnixListener::bind(root.join("second")).unwrap();

        assert_eq!(share_socket(&root.join("first"), "pulse-native").unwrap(), "/run/pomlet-wayland/pulse-native");
        assert_eq!(share_socket(&root.join("second"), "pulse-native").unwrap(), "/run/pomlet-wayland/pulse-native");
        let shared = paths::socket_share().join("pulse-native");
        std::os::unix::net::UnixStream::connect(&shared).unwrap();
        second.set_nonblocking(true).unwrap();
        first.set_nonblocking(true).unwrap();
        assert!(second.accept().is_ok());
        assert!(first.accept().is_err());
        assert_eq!(fs::read_dir(paths::socket_share()).unwrap().count(), 1);
        assert!(share_socket(&root.join("missing"), "wayland-0").is_err());
        fs::remove_dir_all(&root).unwrap();
    }
}
