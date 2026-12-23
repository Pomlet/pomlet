//! XDG and installation directories.

use std::env;
use std::fs;
use std::path::{Path, PathBuf};

fn home() -> PathBuf {
    env::var_os("HOME").map(PathBuf::from).unwrap_or_else(|| PathBuf::from("/"))
}

/// An XDG base directory: the variable if it holds an absolute path, else FALLBACK in the home
/// directory. The specification says to ignore empty and relative values.
fn xdg(variable: &str, fallback: &str) -> PathBuf {
    absolute_variable(variable).unwrap_or_else(|| home().join(fallback))
}

fn absolute_variable(variable: &str) -> Option<PathBuf> {
    env::var_os(variable).map(PathBuf::from).filter(|path| path.is_absolute())
}

pub fn config() -> PathBuf {
    xdg("XDG_CONFIG_HOME", ".config")
}

pub fn profile() -> PathBuf {
    config().join("pomlet/profile.json")
}

fn state_home() -> PathBuf {
    xdg("XDG_STATE_HOME", ".local/state")
}

pub fn state() -> PathBuf {
    state_home().join("pomlet")
}

/// The name of the project before Pomlet. Its prefixes stay where they are: a host prefix's path
/// is its keybag ID.
pub const FORMER_NAME: &str = "oriel";

/// Moves the configuration and state of the former name to the current one, once.
pub fn migrate_legacy() {
    let renamed = [
        (config().join(FORMER_NAME), config().join("pomlet")),
        (state_home().join(FORMER_NAME), state()),
    ];
    for (old, new) in renamed {
        if !new.exists() && fs::symlink_metadata(&old).is_ok() {
            let _ = fs::rename(&old, &new);
        }
    }
}

pub fn data() -> PathBuf {
    xdg("XDG_DATA_HOME", ".local/share")
}

pub fn runtime() -> PathBuf {
    absolute_variable("XDG_RUNTIME_DIR")
        .unwrap_or_else(|| PathBuf::from(format!("/run/user/{}", rustix::process::getuid().as_raw())))
}

/// The compositor and sound server sockets reach the container as hard links in a directory of
/// their own, so the container sees neither the rest of the runtime directory nor the sockets of
/// an earlier session. The name predates the sound server socket; existing containers mount it.
pub fn socket_share() -> PathBuf {
    runtime().join("pomlet-wayland")
}

pub const SOCKET_MOUNT: &str = "/run/pomlet-wayland";

/// The PulseAudio socket that libpulse would connect to: the first local server PULSE_SERVER
/// names, else `pulse/native` in the runtime directory. None when PULSE_SERVER names only
/// network servers or no socket exists.
pub fn pulse_socket() -> Option<PathBuf> {
    match env::var("PULSE_SERVER").ok().filter(|servers| !servers.trim().is_empty()) {
        Some(servers) => servers.split_whitespace().find_map(pulse_unix_path),
        None => Some(runtime().join("pulse/native")),
    }
    .filter(|socket| socket.exists())
}

/// The socket path of one PULSE_SERVER entry (`[{machine}]unix:PATH` or `[{machine}]PATH`).
fn pulse_unix_path(server: &str) -> Option<PathBuf> {
    let server = match server.strip_prefix('{') {
        Some(rest) => rest.split_once('}')?.1,
        None => server,
    };
    let path = Path::new(server.strip_prefix("unix:").unwrap_or(server));
    path.is_absolute().then(|| path.to_owned())
}

/// Native helpers live in POMLET_LIBEXEC, in the directory a package built the launcher with
/// (POMLET_LIBEXEC_DIR), or in `libexec/pomlet` next to the `bin` directory of this program.
pub fn libexec() -> PathBuf {
    if let Some(directory) = env::var_os("POMLET_LIBEXEC") {
        return PathBuf::from(directory);
    }

    if let Some(directory) = option_env!("POMLET_LIBEXEC_DIR") {
        return PathBuf::from(directory);
    }

    env::current_exe()
        .ok()
        .and_then(|exe| exe.parent().and_then(Path::parent).map(|root| root.join("libexec/pomlet")))
        .unwrap_or_else(|| PathBuf::from("/usr/libexec/pomlet"))
}

/// The command desktop entries run: this program, or the wrapper that names itself in
/// POMLET_COMMAND (Nix), by the PATH entry that reaches it, so an entry survives upgrades that move
/// the real binary.
pub fn command() -> PathBuf {
    let program = env::var_os("POMLET_COMMAND")
        .map(PathBuf::from)
        .or_else(|| env::current_exe().ok())
        .unwrap_or_else(|| PathBuf::from("pomlet"));
    let real = program.canonicalize().unwrap_or_else(|_| program.clone());
    env::var_os("PATH")
        .into_iter()
        .flat_map(|path| env::split_paths(&path).collect::<Vec<_>>())
        .map(|directory| directory.join("pomlet"))
        .find(|candidate| candidate.canonicalize().is_ok_and(|resolved| resolved == real))
        .unwrap_or(program)
}

#[cfg(test)]
pub mod tests {
    use super::*;
    use std::sync::{Mutex, MutexGuard};

    static ENVIRONMENT: Mutex<()> = Mutex::new(());

    const VARIABLES: [&str; 5] = ["HOME", "XDG_CONFIG_HOME", "XDG_DATA_HOME", "XDG_STATE_HOME", "XDG_RUNTIME_DIR"];

    /// Holds the process environment for one test: HOME is HOME, the XDG variables are as given
    /// or unset, and the previous values return on drop.
    pub struct Environment {
        saved: Vec<(&'static str, Option<std::ffi::OsString>)>,
        _lock: MutexGuard<'static, ()>,
    }

    impl Environment {
        pub fn new(home: &Path, xdg: &[(&str, &str)]) -> Environment {
            let lock = ENVIRONMENT.lock().unwrap_or_else(|poisoned| poisoned.into_inner());
            let saved = VARIABLES.iter().map(|&name| (name, env::var_os(name))).collect();
            for name in VARIABLES {
                env::remove_var(name);
            }
            env::set_var("HOME", home);
            for (name, value) in xdg {
                env::set_var(name, value);
            }
            Environment { saved, _lock: lock }
        }

        /// Puts empty executables named NAMES in DIRECTORY ahead of PATH, until drop.
        pub fn with_commands(&mut self, directory: &Path, names: &[&str]) {
            use std::os::unix::fs::PermissionsExt;

            fs::create_dir_all(directory).unwrap();
            for name in names {
                let path = directory.join(name);
                fs::write(&path, "").unwrap();
                fs::set_permissions(&path, fs::Permissions::from_mode(0o755)).unwrap();
            }
            let path = env::var_os("PATH");
            let rest = path.as_deref().map(env::split_paths).into_iter().flatten();
            env::set_var("PATH", env::join_paths(std::iter::once(directory.to_owned()).chain(rest)).unwrap());
            self.saved.push(("PATH", path));
        }
    }

    impl Drop for Environment {
        fn drop(&mut self) {
            for (name, value) in &self.saved {
                match value {
                    Some(value) => env::set_var(name, value),
                    None => env::remove_var(name),
                }
            }
        }
    }

    const HOME: &str = "/nonexistent/home";

    #[test]
    fn unset_variables_fall_back_to_the_home_directory() {
        let _environment = Environment::new(Path::new(HOME), &[]);

        assert_eq!(config(), Path::new("/nonexistent/home/.config"));
        assert_eq!(profile(), Path::new("/nonexistent/home/.config/pomlet/profile.json"));
        assert_eq!(state(), Path::new("/nonexistent/home/.local/state/pomlet"));
        assert_eq!(data(), Path::new("/nonexistent/home/.local/share"));
        assert_eq!(runtime(), PathBuf::from(format!("/run/user/{}", rustix::process::getuid().as_raw())));
    }

    #[test]
    fn set_variables_replace_the_home_directory() {
        let _environment = Environment::new(
            Path::new(HOME),
            &[
                ("XDG_CONFIG_HOME", "/scratch/config"),
                ("XDG_DATA_HOME", "/scratch/data"),
                ("XDG_STATE_HOME", "/scratch/state"),
                ("XDG_RUNTIME_DIR", "/scratch/runtime"),
            ],
        );

        assert_eq!(profile(), Path::new("/scratch/config/pomlet/profile.json"));
        assert_eq!(state(), Path::new("/scratch/state/pomlet"));
        assert_eq!(runtime(), Path::new("/scratch/runtime"));
    }

    #[test]
    fn empty_and_relative_variables_are_ignored() {
        let _environment = Environment::new(
            Path::new(HOME),
            &[("XDG_CONFIG_HOME", ""), ("XDG_DATA_HOME", "data"), ("XDG_STATE_HOME", ""), ("XDG_RUNTIME_DIR", "")],
        );

        assert_eq!(profile(), Path::new("/nonexistent/home/.config/pomlet/profile.json"));
        assert_eq!(state(), Path::new("/nonexistent/home/.local/state/pomlet"));
        assert!(runtime().starts_with("/run/user"));
    }

    #[test]
    fn legacy_configuration_moves_within_the_xdg_directories() {
        let root = env::temp_dir().join(format!("pomlet-paths-test-{}", std::process::id()));
        let config_home = root.join("config");
        fs::create_dir_all(config_home.join(FORMER_NAME)).unwrap();
        fs::write(config_home.join(FORMER_NAME).join("profile.json"), "{}").unwrap();
        let _environment = Environment::new(
            &root.join("home"),
            &[("XDG_CONFIG_HOME", config_home.to_str().unwrap()), ("XDG_STATE_HOME", root.join("state").to_str().unwrap())],
        );

        migrate_legacy();

        assert!(profile().is_file());
        assert!(!root.join("home").exists());
        fs::remove_dir_all(&root).unwrap();
    }

    #[test]
    fn pulse_servers_name_local_sockets_by_path() {
        assert_eq!(pulse_unix_path("unix:/run/user/1/pulse/native"), Some(PathBuf::from("/run/user/1/pulse/native")));
        assert_eq!(pulse_unix_path("/tmp/pulse.sock"), Some(PathBuf::from("/tmp/pulse.sock")));
        assert_eq!(pulse_unix_path("{0123abcd}unix:/tmp/p"), Some(PathBuf::from("/tmp/p")));
        assert_eq!(pulse_unix_path("tcp:localhost:4713"), None);
        assert_eq!(pulse_unix_path("localhost"), None);
        assert_eq!(pulse_unix_path("{unterminated"), None);
    }
}
