//! Creating, checking and removing the runtime: a container, or a prefix of the host's Darling.

use std::env;
use std::fs;
use std::io::{BufRead, IsTerminal, Write};
use std::os::unix::fs::PermissionsExt;
use std::path::{Path, PathBuf};
use std::process::{Command, ExitCode, Stdio};

use anyhow::{bail, Context, Result};
use clap::{Args, Parser};

use crate::container::{self, podman, Container, Host, Runtime};
use crate::desktop;
use crate::helpers::{host_keybag, keybag_arguments};
use crate::keychain;
use crate::paths;
use crate::profile::Profile;
use crate::session::{self, Session};

const IMAGE: &str = "localhost/pomlet-runtime:latest";
/// Placeholder digest until the first published runtime image (`just release`).
const RELEASE_IMAGE: &str = "ghcr.io/pomlet/pomlet-runtime@sha256:0000000000000000000000000000000000000000000000000000000000000000";

/// The container's PID 1 keeps a stable machine identity inside the prefix. Darling refuses to
/// initialize a non-empty prefix, so a fresh one gets the identity only once setup has
/// initialized it (PERSIST_MACHINE_ID).
const CONTAINER_INIT: &str = "umask 077
if [ -s /prefix/private/var/db/pomlet-machine-id ]; then
    cp /prefix/private/var/db/pomlet-machine-id /etc/machine-id
else
    tr -d - < /proc/sys/kernel/random/uuid > /etc/machine-id
fi
exec sleep infinity";
const PERSIST_MACHINE_ID: &str = "umask 077
mkdir -p /prefix/private/var/db
[ -s /prefix/private/var/db/pomlet-machine-id ] || cp /etc/machine-id /prefix/private/var/db/pomlet-machine-id";

#[derive(Args)]
pub struct SetupArgs {
    #[arg(long, default_value = "pomlet", hide = true)]
    container: String,
    #[arg(long, default_value = IMAGE, hide = true)]
    image: String,
    #[arg(long, default_value = "pomlet-prefix", hide = true)]
    volume: String,
    #[arg(long, default_value = RELEASE_IMAGE, hide = true)]
    remote_image: String,
    /// CPU limit.
    #[arg(long, default_value_t = 4.0)]
    cpus: f64,
    /// Memory limit.
    #[arg(long, default_value = "6g")]
    memory: String,
    /// Host directory applications may open documents from (repeatable; default: your home).
    #[arg(long)]
    share: Vec<PathBuf>,
    /// Also install this .pkg or .dmg.
    #[arg(long, value_name = "PATH")]
    pkg: Option<PathBuf>,
    /// Run the host's Darling instead of a container, with a prefix directory (default: ~/.local/share/pomlet/prefix).
    #[arg(long)]
    host: bool,
    /// The host Darling prefix.
    #[arg(long, requires = "host")]
    prefix: Option<PathBuf>,
    /// The host's `darling` program (default: from PATH).
    #[arg(long, requires = "host")]
    darling: Option<PathBuf>,
}

impl SetupArgs {
    pub fn defaults() -> SetupArgs {
        #[derive(Parser)]
        struct Defaults {
            #[command(flatten)]
            args: SetupArgs,
        }
        Defaults::parse_from(["pomlet"]).args
    }
}

fn ensure_image(image: &str, remote: &str) -> Result<()> {
    if session::quiet(podman().args(["image", "exists", image])).status()?.success() {
        return Ok(());
    }
    if remote == RELEASE_IMAGE && RELEASE_IMAGE.ends_with(&"0".repeat(64)) {
        bail!("image {image} is missing and no runtime image is published; run Darling on the host with `pomlet setup --host` after installing pomlet-darling, or build the image in a Pomlet checkout with `just runtime-image`");
    }
    if !podman().args(["pull", remote]).stdout(Stdio::null()).status()?.success() {
        bail!("image {image} is missing and {remote} could not be pulled; build it in a Pomlet checkout with `just runtime-image`");
    }
    container::run(podman().args(["tag", remote, image]))
}

fn setup_keychain(session: &Session) {
    // Launches keep the managed keychain unlocked once this marker exists.
    let result = (|| -> Result<bool> {
        let bootstrap = session.profile.applications.user_bootstrap.then_some(0);
        Ok(keychain::ensure(session, &session.profile.runtime.environment, bootstrap)?.managed)
    })();
    match result {
        Ok(true) => {
            let _ = fs::create_dir_all(paths::state());
            let _ = fs::write(paths::state().join("keychain.enabled"), "");
        }
        Ok(false) => {}
        Err(error) => eprintln!("pomlet: keychain setup failed ({error:#}); applications will not keep their sign-in"),
    }
}

pub fn setup(profile_path: &Path, args: &SetupArgs) -> Result<ExitCode> {
    let package = args.pkg.as_deref().map(Path::canonicalize).transpose()?;
    // The pomlet-darling packages install Darling without Podman, so setup uses the host's Darling then.
    let host = args.host || (!session::command_exists("podman") && session::command_exists("darling"));
    let prefix = if host { Some(setup_host(args)?) } else { setup_container(args).map(|()| None)? };
    let ready = match &prefix {
        Some(prefix) => format!("the Darling prefix {}", prefix.display()),
        None => format!("container {}", args.container),
    };

    // An existing profile keeps its other settings and only changes its runtime.
    let mut profile = Profile::load(profile_path).unwrap_or_else(|_| Profile::new("", None, None));
    profile.runtime.container = if host { String::new() } else { args.container.clone() };
    if profile.runtime.prefix != prefix {
        profile.runtime.keychain_path = None;
    }
    profile.runtime.prefix = prefix;
    profile.runtime.darling = if host { args.darling.as_deref().map(absolute).transpose()? } else { None };
    profile.save(profile_path)?;

    let session = Session::load(profile_path)?;
    setup_keychain(&session);
    match package {
        Some(package) => crate::install::install(profile_path, &package, false),
        None => {
            desktop::sync(&session.prefix()?)?;
            println!("pomlet: {ready} is ready; install applications with `pomlet install PKG`");
            Ok(ExitCode::SUCCESS)
        }
    }
}

/// Creates or checks the host Darling prefix, and returns it.
fn setup_host(args: &SetupArgs) -> Result<PathBuf> {
    let prefix = absolute(&args.prefix.clone().unwrap_or_else(|| paths::data().join("pomlet/prefix")))?;
    let darling = match &args.darling {
        Some(darling) => absolute(darling)?,
        None => session::find_command("darling").context("Darling is not installed on this host; install it or set up the container runtime")?,
    };
    if let Some(problem) = host_problem(&darling) {
        bail!("{problem}");
    }
    if let Some(parent) = prefix.parent() {
        fs::create_dir_all(parent)?;
    }

    // The first shell creates the prefix, or checks an existing one.
    let runtime = Runtime::Host(Host { darling, prefix: prefix.clone() });
    container::run(runtime.darling(["/usr/bin/true"]).stdin(Stdio::null()))?;
    Ok(prefix)
}

/// Why this kernel cannot run the host's Darling, which runs each prefix in a user namespace of its
/// own and mounts an overlay inside it.
fn host_problem(darling: &Path) -> Option<String> {
    let setting = |path: &str| fs::read_to_string(path).ok().map(|value| value.trim().to_owned());
    let release = setting("/proc/sys/kernel/osrelease").unwrap_or_default();
    let mut version = release.split(|c: char| !c.is_ascii_digit()).filter_map(|part| part.parse::<u32>().ok());
    if (version.next().unwrap_or(0), version.next().unwrap_or(0)) < (5, 11) {
        return Some(format!("Linux 5.11 or newer is needed for overlay mounts in user namespaces; this is {release}"));
    }
    if setting("/proc/sys/user/max_user_namespaces").as_deref() == Some("0") {
        return Some("user namespaces are disabled; enable them with `sudo sysctl -w user.max_user_namespaces=28633`".into());
    }
    if setting("/proc/sys/kernel/unprivileged_userns_clone").as_deref() == Some("0") {
        return Some("unprivileged user namespaces are disabled; enable them with `sudo sysctl -w kernel.unprivileged_userns_clone=1`".into());
    }
    // Ubuntu's AppArmor allows them only to programs with a profile, which the Debian package and the snap have.
    let profiled = Path::new("/etc/apparmor.d/pomlet-darling").exists() || darling.starts_with("/snap");
    if setting("/proc/sys/kernel/apparmor_restrict_unprivileged_userns").as_deref() == Some("1") && !profiled {
        return Some(format!(
            "AppArmor restricts user namespaces to programs with a profile, and {} has none; install Pomlet's Debian package, or allow them with `sudo sysctl -w kernel.apparmor_restrict_unprivileged_userns=0`",
            darling.display()
        ));
    }
    None
}

/// Moves the host prefix that the profile keeps in the former name's data directory to Pomlet's,
/// once and while it is stopped. The profile keeps the old path for the keychain state keyed to it,
/// so the keychain stays readable.
pub fn migrate_legacy_prefix(profile_path: &Path) {
    let legacy = paths::data().join(paths::FORMER_NAME).join("prefix");
    let target = paths::data().join("pomlet/prefix");
    match move_prefix(profile_path, &legacy, &target) {
        Ok(true) => eprintln!("pomlet: moved the prefix {} to {}", legacy.display(), target.display()),
        Ok(false) => {}
        Err(error) => eprintln!("pomlet: could not move the prefix {} to {} ({error:#})", legacy.display(), target.display()),
    }
}

fn move_prefix(profile_path: &Path, legacy: &Path, target: &Path) -> Result<bool> {
    let Ok(mut profile) = Profile::load(profile_path) else { return Ok(false) };
    if profile.runtime.prefix.as_deref() != Some(legacy) || !legacy.is_dir() || fs::symlink_metadata(target).is_ok() {
        return Ok(false);
    }

    let host = Host { darling: session::host_darling(&profile), prefix: legacy.to_owned() };
    if host.running() {
        return Ok(false);
    }

    if let Some(parent) = target.parent() {
        fs::create_dir_all(parent)?;
    }
    profile.runtime.keychain_path = Some(profile.keychain_path(legacy).to_owned());
    profile.runtime.prefix = Some(target.to_owned());
    fs::rename(legacy, target)?;
    if let Err(error) = profile.save(profile_path) {
        let _ = fs::rename(target, legacy);
        return Err(error);
    }

    let stale = workdir(legacy);
    if stale.symlink_metadata().is_ok() {
        let _ = make_writable(&stale).and_then(|()| Ok(fs::remove_dir_all(&stale)?));
    }
    if let Some(parent) = legacy.parent() {
        let _ = fs::remove_dir(parent);
    }
    Ok(true)
}

/// Later commands run elsewhere, so relative paths are made absolute; symbolic links stay, such as
/// a Nix result link that follows rebuilds.
fn absolute(path: &Path) -> Result<PathBuf> {
    Ok(if path.is_absolute() { path.to_owned() } else { env::current_dir()?.join(path) })
}

fn setup_container(args: &SetupArgs) -> Result<()> {
    if container::exists(&args.container) {
        bail!("container {} already exists; use `pomlet install PKG` or `pomlet uninstall`", args.container);
    }
    ensure_image(&args.image, &args.remote_image)?;
    if !session::quiet(podman().args(["volume", "exists", &args.volume])).status()?.success() {
        container::run(podman().args(["volume", "create", &args.volume]).stdout(Stdio::null()))?;
    }
    let mut shares = args.share.clone();
    if shares.is_empty() {
        shares.push(env::var_os("HOME").map(PathBuf::from).context("HOME is not set")?);
    }
    let shares: Vec<PathBuf> = shares.iter().map(|share| share.canonicalize()).collect::<Result<_, _>>()?;
    fs::create_dir_all(paths::wayland_share())?;

    let mut create = podman();
    create
        .args(["create", "--name", &args.container, "--privileged", "--security-opt", "unmask=all"])
        .args(["--cpus", &args.cpus.to_string(), "--memory", &args.memory, "--memory-swap", &args.memory])
        .args(["-e", "DPREFIX=/prefix"])
        .args(["-v", &format!("{}:/prefix", args.volume), "-v", "/tmp/.X11-unix:/tmp/.X11-unix"])
        .args(["-v", &format!("{}:{}", paths::wayland_share().display(), paths::WAYLAND_MOUNT)])
        .args(shares.iter().map(|share| format!("-v={0}:{0}", share.display())))
        .args(["--stop-timeout", "5", &args.image, "/bin/sh", "-ec", CONTAINER_INIT])
        .stdout(Stdio::null());
    container::run(&mut create)?;
    container::run(podman().args(["start", &args.container]).stdout(Stdio::null()))?;
    let runtime = Runtime::Container(Container { name: args.container.clone() });
    // The first shell populates the prefix from the image's Darling tree.
    container::run(runtime.darling(["/usr/bin/true"]).stdin(Stdio::null()))?;
    container::run(podman().args(["exec", &args.container, "/bin/sh", "-ec", PERSIST_MACHINE_ID]))?;
    Ok(())
}

pub fn uninstall(profile_path: &Path, yes: bool, purge: bool) -> Result<ExitCode> {
    let profile = Profile::load(profile_path).ok();
    let name = profile.as_ref().map(|p| p.runtime.container.clone()).unwrap_or_else(|| "pomlet".into());
    let host_prefix = profile.as_ref().and_then(|p| p.runtime.prefix.clone());
    let mut container_name = None;
    let mut volume = host_prefix.is_none().then(|| "pomlet-prefix".to_owned());
    if host_prefix.is_none() && container::exists(&name) {
        let runtime = Container { name: name.clone() };
        volume = runtime.info()?.mounts.into_iter().find(|m| m.destination == Path::new("/prefix")).and_then(|m| m.name);
        container_name = Some(name);
    }
    let volume = volume.filter(|volume| purge && session::quiet(podman().args(["volume", "exists", volume])).status().is_ok_and(|s| s.success()));
    let host_prefix = host_prefix.filter(|prefix| purge && prefix.exists());
    let state = paths::state();
    let state = (purge && state.exists()).then_some(state);
    let entries = desktop::entries_exist();
    let profile_exists = profile_path.exists();

    let mut targets = Vec::new();
    targets.extend(container_name.iter().map(|c| format!("container {c}")));
    if entries {
        targets.push("the desktop entries".into());
    }
    if profile_exists {
        targets.push(profile_path.display().to_string());
    }
    targets.extend(volume.iter().map(|v| format!("volume {v} (the applications and their sign-in)")));
    targets.extend(host_prefix.iter().map(|p| format!("{} (the applications and their sign-in)", p.display())));
    targets.extend(state.iter().map(|s| format!("{} (keychain, logs and web sign-in data)", s.display())));
    if targets.is_empty() {
        println!("pomlet: nothing to remove");
        return Ok(ExitCode::SUCCESS);
    }
    println!("pomlet: removing\n  {}", targets.join("\n  "));
    if !purge {
        println!("pomlet: keeping the prefix and keychain state; --purge removes them");
    }
    if !yes {
        if !std::io::stdin().is_terminal() {
            bail!("confirmation needs a terminal; pass --yes");
        }
        print!("Continue? [y/N] ");
        std::io::stdout().flush()?;
        let mut answer = String::new();
        std::io::stdin().lock().read_line(&mut answer)?;
        if !matches!(answer.trim().to_ascii_lowercase().as_str(), "y" | "yes") {
            return Ok(ExitCode::from(1));
        }
    }

    if let Some(name) = &container_name {
        container::run(podman().args(["rm", "-f", name]).stdout(Stdio::null()))?;
    }
    if entries {
        desktop::remove()?;
    }
    if profile_exists {
        fs::remove_file(profile_path)?;
    }
    let keybag = if let Some(volume) = &volume {
        container::run(podman().args(["volume", "rm", volume]).stdout(Stdio::null()))?;
        Some(volume.clone())
    } else if let Some(prefix) = &host_prefix {
        if let Some(profile) = &profile {
            let host = Host { darling: session::host_darling(profile), prefix: prefix.clone() };
            let _ = session::quiet(host.command().arg("shutdown")).status();
        }
        remove_prefix(prefix)?;
        profile.as_ref().map(|profile| host_keybag(profile, prefix))
    } else {
        None
    };
    let keystore = profile.as_ref().and_then(|p| session::native_tool(p, "keystore_helper", "pomlet-keystore"));
    if let (Some(keybag), Some(keystore)) = (keybag, keystore) {
        let forgot = Command::new(keystore)
            .args(["--forget", "--keybag", &keybag, "--state-directory"])
            .arg(paths::state().join("keystore"))
            .status()?;
        if !forgot.success() {
            eprintln!("pomlet: could not remove the keychain key from the Secret Service");
        }
    }
    if let Some(state) = state {
        // Removes the keychain unlock files without opening them.
        fs::remove_dir_all(state)?;
    }
    Ok(ExitCode::SUCCESS)
}

/// Removes a host Darling prefix, whose directories may be read-only, and its overlay work directory.
fn remove_prefix(prefix: &Path) -> Result<()> {
    for tree in [prefix, &workdir(prefix)] {
        if tree.symlink_metadata().is_ok() {
            make_writable(tree).and_then(|()| Ok(fs::remove_dir_all(tree)?)).with_context(|| format!("cannot remove {}", tree.display()))?;
        }
    }
    Ok(())
}

/// The overlay work directory that Darling keeps beside PREFIX and recreates on start.
fn workdir(prefix: &Path) -> PathBuf {
    let mut workdir = prefix.as_os_str().to_owned();
    workdir.push(".workdir");
    PathBuf::from(workdir)
}

fn make_writable(directory: &Path) -> Result<()> {
    fs::set_permissions(directory, fs::Permissions::from_mode(0o700))?;
    for entry in fs::read_dir(directory)? {
        let entry = entry?;
        if entry.file_type()?.is_dir() {
            make_writable(&entry.path())?;
        }
    }
    Ok(())
}

pub fn doctor(profile_path: &Path) -> Result<ExitCode> {
    let mut healthy = true;
    let mut check = |name: &str, ok: bool, hint: &str| {
        healthy &= ok;
        let hint = if ok || hint.is_empty() { String::new() } else { format!(" — {hint}") };
        println!("{} {name}{hint}", if ok { "ok   " } else { "FAIL " });
    };
    let session = Session::load(profile_path);
    match session.as_ref().map(|session| &session.runtime) {
        Ok(Runtime::Host(host)) => {
            let darling = host.darling.is_absolute().then(|| host.darling.clone()).or_else(|| session::find_command("darling"));
            check("darling", darling.as_ref().is_some_and(|darling| darling.is_file()), "install Darling, or set up the container runtime");
            let problem = darling.as_deref().and_then(host_problem);
            check("user namespaces", problem.is_none(), problem.as_deref().unwrap_or_default());
        }
        _ => check("podman", session::command_exists("podman"), "install podman"),
    }
    check("dbus-daemon", session::command_exists("dbus-daemon"), "install dbus");
    check("display", env::var_os("WAYLAND_DISPLAY").is_some() || env::var_os("DISPLAY").is_some(), "run under a Wayland compositor or X11");
    let Ok(session) = session else {
        check(&format!("profile {}", profile_path.display()), false, "run `pomlet setup`");
        return Ok(ExitCode::FAILURE);
    };
    let (info, ready) = match &session.runtime {
        Runtime::Container(container) => {
            let info = container.info().ok();
            check(&format!("container {}", container.name), info.is_some(), "run `pomlet setup`");
            let ready = info.is_some();
            (info, ready)
        }
        Runtime::Host(host) => {
            let ready = host.prefix.is_dir();
            check(&format!("Darling prefix {}", host.prefix.display()), ready, "run `pomlet setup --host`");
            (None, ready)
        }
    };
    if ready {
        let installed = session.prefix().map(|prefix| crate::apps::installed(&prefix)).unwrap_or_default();
        let names: Vec<_> = installed.iter().filter(|b| !b.is_runtime()).map(|b| format!("{} {}", b.name, b.version)).collect();
        check(
            &format!("applications: {}", if names.is_empty() { "none".into() } else { names.join(", ") }),
            !names.is_empty(),
            "install one with `pomlet install PKG`",
        );
    }
    if let Some(info) = &info {
        let home = env::var_os("HOME").map(PathBuf::from).unwrap_or_default();
        let shared = info.mounts.iter().any(|m| {
            !["/prefix", "/tmp/.X11-unix", paths::WAYLAND_MOUNT].contains(&m.destination.to_string_lossy().as_ref()) && home.starts_with(&m.source)
        });
        check("home directory shared", shared, "documents outside the prefix cannot be opened; recreate with `pomlet uninstall` and `pomlet setup`");
        if env::var_os("WAYLAND_DISPLAY").is_some() {
            check(
                "Wayland socket shared",
                info.mounts.iter().any(|m| m.destination == Path::new(paths::WAYLAND_MOUNT)),
                "applications use X11 until you recreate the container with `pomlet uninstall` and `pomlet setup`",
            );
        }
        check("resource limits", info.host_config.nano_cpus > 0 && info.host_config.memory > 0, "recreate with `pomlet uninstall` and `pomlet setup`");
    }
    let profile = &session.profile;
    let webview = session::native_tool(profile, "webview_helper", "darling-native-webview");
    check("native WebKit helper", webview.is_some(), "install Pomlet with its native helpers (sign-in needs them)");
    if let Some(webview) = webview {
        let mut command = Command::new(webview);
        command.arg("--check-runtime");
        if let Some(modules) = env::var_os("POMLET_GIO_MODULES").map(PathBuf::from).or_else(|| profile.native.gio_modules.clone()) {
            command.env("GIO_EXTRA_MODULES", modules);
        }
        check("GLib TLS provider", session::quiet(&mut command).status().is_ok_and(|s| s.success()), "install glib-networking");
    }
    check("system-browser sign-in helper", session::native_tool(profile, "auth_helper", "pomlet-auth-session").is_some(), "install Pomlet with its native helpers");
    let keystore = session::native_tool(profile, "keystore_helper", "pomlet-keystore");
    check("keychain-key helper", keystore.is_some(), "install Pomlet with its native helpers (applications need it to stay signed in)");
    if let (Some(keystore), true) = (keystore, ready) {
        let backend = Command::new(keystore).arg("--backend").args(keybag_arguments(&session)?).stderr(Stdio::null()).output()?;
        let backend = String::from_utf8_lossy(&backend.stdout).trim().to_owned();
        let place = match backend.as_str() {
            "secret-service" => "the Secret Service (desktop keyring)".to_owned(),
            "file" => format!("{} (no Secret Service answered)", paths::state().join("keystore").display()),
            _ => "neither yet; it is created on first use".to_owned(),
        };
        println!("info  keychain key in {place}");
    }
    let overrides: Vec<_> = profile.runtime.environment.keys().filter(|k| k.starts_with("DYLD_")).cloned().collect();
    if !overrides.is_empty() {
        check("no DYLD overrides", false, &format!("the profile still injects {}", overrides.join(", ")));
    }
    check("desktop entries", desktop::entries_exist(), "run `pomlet desktop`");
    Ok(if healthy { ExitCode::SUCCESS } else { ExitCode::FAILURE })
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::paths::tests::Environment;

    #[test]
    fn a_profile_prefix_wins_over_the_data_directory() {
        let root = env::temp_dir().join(format!("pomlet-setup-test-{}", std::process::id()));
        let profile_path = root.join("config/pomlet/profile.json");
        Profile::new("", Some("/elsewhere/prefix".into()), None).save(&profile_path).unwrap();
        let _environment = Environment::new(
            &root.join("home"),
            &[("XDG_CONFIG_HOME", root.join("config").to_str().unwrap()), ("XDG_DATA_HOME", root.join("data").to_str().unwrap())],
        );

        assert_eq!(paths::profile(), profile_path);
        let session = Session::load(&paths::profile()).unwrap();
        assert!(matches!(session.runtime, Runtime::Host(host) if host.prefix == Path::new("/elsewhere/prefix")));
        fs::remove_dir_all(&root).unwrap();
    }

    /// A profile in a scratch XDG tree that names DATA/oriel/prefix, which holds one file.
    fn legacy_setup(name: &str) -> (PathBuf, PathBuf, PathBuf, Environment) {
        let root = env::temp_dir().join(format!("pomlet-setup-{name}-{}", std::process::id()));
        let legacy = root.join("data").join(paths::FORMER_NAME).join("prefix");
        fs::create_dir_all(&legacy).unwrap();
        fs::write(legacy.join("file"), "kept").unwrap();
        let profile_path = root.join("config/pomlet/profile.json");
        Profile::new("", Some(legacy.clone()), Some("/nonexistent/darling".into())).save(&profile_path).unwrap();
        let environment = Environment::new(
            &root.join("home"),
            &[("XDG_CONFIG_HOME", root.join("config").to_str().unwrap()), ("XDG_DATA_HOME", root.join("data").to_str().unwrap())],
        );
        (root, legacy, profile_path, environment)
    }

    #[test]
    fn a_legacy_prefix_moves_and_keeps_its_keybag() {
        let (root, legacy, profile_path, _environment) = legacy_setup("move");
        let stale = workdir(&legacy).join("work");
        fs::create_dir_all(&stale).unwrap();
        fs::set_permissions(&stale, fs::Permissions::from_mode(0o000)).unwrap();
        let before = Session::load(&profile_path).unwrap();
        let (keybag, keychain) = (host_keybag(&before.profile, &legacy), before.keychain_name());

        migrate_legacy_prefix(&profile_path);

        let target = root.join("data/pomlet/prefix");
        assert_eq!(fs::read_to_string(target.join("file")).unwrap(), "kept");
        assert!(!root.join("data").join(paths::FORMER_NAME).exists());
        let profile = Profile::load(&profile_path).unwrap();
        assert_eq!(profile.runtime.prefix.as_deref(), Some(target.as_path()));
        assert_eq!(host_keybag(&profile, &target), keybag);
        assert_eq!(Session::load(&profile_path).unwrap().keychain_name(), keychain);
        fs::remove_dir_all(&root).unwrap();
    }

    #[test]
    fn a_legacy_prefix_stays_when_the_pomlet_prefix_exists() {
        let (root, legacy, profile_path, _environment) = legacy_setup("exists");
        fs::create_dir_all(root.join("data/pomlet/prefix")).unwrap();

        migrate_legacy_prefix(&profile_path);

        assert!(legacy.join("file").is_file());
        let profile = Profile::load(&profile_path).unwrap();
        assert_eq!(profile.runtime.prefix.as_deref(), Some(legacy.as_path()));
        assert_eq!(profile.runtime.keychain_path, None);
        fs::remove_dir_all(&root).unwrap();
    }

    #[test]
    fn a_running_legacy_prefix_stays() {
        let (root, legacy, profile_path, _environment) = legacy_setup("running");
        fs::write(legacy.join(".init.pid"), std::process::id().to_string()).unwrap();

        migrate_legacy_prefix(&profile_path);

        assert!(legacy.join("file").is_file());
        assert!(!root.join("data/pomlet/prefix").exists());
        fs::remove_dir_all(&root).unwrap();
    }

    #[test]
    fn a_prefix_elsewhere_stays() {
        let (root, legacy, profile_path, _environment) = legacy_setup("elsewhere");
        let elsewhere = root.join("elsewhere");
        Profile::new("", Some(elsewhere.clone()), None).save(&profile_path).unwrap();

        migrate_legacy_prefix(&profile_path);

        assert!(legacy.join("file").is_file());
        let profile = Profile::load(&profile_path).unwrap();
        assert_eq!(profile.runtime.prefix.as_deref(), Some(elsewhere.as_path()));
        fs::remove_dir_all(&root).unwrap();
    }
}
