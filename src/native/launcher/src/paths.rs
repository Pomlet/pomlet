//! XDG and installation directories.

use std::env;
use std::fs;
use std::path::{Path, PathBuf};

fn home() -> PathBuf {
    env::var_os("HOME").map(PathBuf::from).unwrap_or_else(|| PathBuf::from("/"))
}

fn xdg(variable: &str, fallback: &str) -> PathBuf {
    env::var_os(variable)
        .map(PathBuf::from)
        .filter(|path| path.is_absolute())
        .unwrap_or_else(|| home().join(fallback))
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

/// Moves the configuration and state of the former name, then the profile and keychain state of
/// launchers that served a single application to their application-neutral places, once.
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

    let moves = [
        (config().join("pomlet/word.json"), profile()),
        (state().join("word/keychain"), state().join("keychain")),
        (state().join("word/keychain.enabled"), state().join("keychain.enabled")),
    ];
    for (old, new) in moves {
        if !new.exists() && fs::symlink_metadata(&old).is_ok() {
            let _ = fs::rename(&old, &new);
        }
    }

    let _ = fs::remove_dir(state().join("word"));
}

pub fn data() -> PathBuf {
    xdg("XDG_DATA_HOME", ".local/share")
}

pub fn runtime() -> PathBuf {
    env::var_os("XDG_RUNTIME_DIR")
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from(format!("/run/user/{}", rustix::process::getuid().as_raw())))
}

/// The compositor socket reaches the container as a hard link in a directory of its own, so the
/// container sees neither the rest of the runtime directory nor the socket of an earlier session.
pub fn wayland_share() -> PathBuf {
    runtime().join("pomlet-wayland")
}

pub const WAYLAND_MOUNT: &str = "/run/pomlet-wayland";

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
