//! The launcher profile, `~/.config/pomlet/profile.json`. A host with Darling installed needs none
//! unless it departs from the defaults.
//!
//! Development settings that the diagnostics in `tools/app-session` use (a pinned executable, a
//! test document, nested displays and workspace placement) are kept but ignored here.

use std::collections::BTreeMap;
use std::fs;
use std::path::{Path, PathBuf};

use anyhow::{bail, Context, Result};
use serde::{Deserialize, Serialize};

use crate::{paths, session};

pub const NO_DARLING: &str = "Darling is not installed; install the pomlet-darling package, or set up a container with `pomlet setup --container`";

#[derive(Serialize, Deserialize)]
pub struct Profile {
    #[serde(default)]
    pub runtime: Runtime,
    #[serde(default)]
    pub applications: Applications,
    #[serde(default)]
    pub native: Native,
    #[serde(flatten)]
    pub other: serde_json::Map<String, serde_json::Value>,
}

#[derive(Serialize, Deserialize, Default)]
pub struct Runtime {
    /// The Podman container that runs Darling, unless `prefix` is set.
    #[serde(default)]
    pub container: String,
    /// Run the host's Darling with this prefix directory instead of a container.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub prefix: Option<PathBuf>,
    /// The host's `darling` program; by default the one on PATH.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub darling: Option<PathBuf>,
    /// How the host's Darling runs the prefix.
    #[serde(default, skip_serializing_if = "is_auto")]
    pub mode: HostMode,
    /// The path a host prefix had before it moved; its keychain state stays keyed to that path.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub keychain_path: Option<PathBuf>,
    #[serde(default)]
    pub environment: BTreeMap<String, String>,
    #[serde(flatten)]
    pub other: serde_json::Map<String, serde_json::Value>,
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum HostMode {
    /// Rootless where this host allows user namespaces, otherwise non-root.
    #[default]
    Auto,
    /// In a user namespace of this user's.
    Rootless,
    /// Without namespaces.
    NonRoot,
}

fn is_auto(mode: &HostMode) -> bool {
    *mode == HostMode::Auto
}

#[derive(Serialize, Deserialize)]
pub struct Applications {
    /// Run applications in the user's launchd bootstrap of the root-owned prefix.
    #[serde(default = "yes")]
    pub user_bootstrap: bool,
    #[serde(flatten)]
    pub other: serde_json::Map<String, serde_json::Value>,
}

#[derive(Serialize, Deserialize, Default)]
pub struct Native {
    pub webview_helper: Option<PathBuf>,
    pub auth_helper: Option<PathBuf>,
    pub keystore_helper: Option<PathBuf>,
    pub gio_modules: Option<PathBuf>,
}

fn yes() -> bool {
    true
}

impl Default for Applications {
    fn default() -> Applications {
        Applications { user_bootstrap: true, other: Default::default() }
    }
}

impl Profile {
    /// The path that keys the keychain state of the host prefix PREFIX.
    pub fn keychain_path<'a>(&'a self, prefix: &'a Path) -> &'a Path {
        self.runtime.keychain_path.as_deref().unwrap_or(prefix)
    }

    /// A profile for the container CONTAINER, or for the host's Darling with the prefix PREFIX.
    pub fn new(container: &str, prefix: Option<PathBuf>, darling: Option<PathBuf>) -> Profile {
        Profile {
            runtime: Runtime { container: container.into(), prefix, darling, mode: HostMode::Auto, keychain_path: None, environment: BTreeMap::new(), other: Default::default() },
            applications: Applications::default(),
            native: Native::default(),
            other: Default::default(),
        }
    }

    /// The profile of a host with Darling installed, which needs no file: the host's Darling with
    /// Pomlet's prefix, rootless where the host allows it.
    pub fn default_host() -> Profile {
        Profile::new("", Some(paths::data().join("pomlet/prefix")), None)
    }

    /// The profile at PATH. Where Darling is installed, a missing file or one that names neither a
    /// container nor a prefix means the host's Darling with the default prefix.
    pub fn load(path: &Path) -> Result<Profile> {
        let darling = session::command_exists("darling");
        if !path.exists() {
            if darling {
                return Ok(Profile::default_host());
            }
            bail!("{NO_DARLING}");
        }

        let text = fs::read_to_string(path).with_context(|| format!("cannot read the profile {}", path.display()))?;
        let mut profile: Profile =
            serde_json::from_str(&text).with_context(|| format!("invalid profile {}", path.display()))?;
        if darling && profile.runtime.container.is_empty() && profile.runtime.prefix.is_none() {
            profile.runtime.prefix = Profile::default_host().runtime.prefix;
        }
        if let Some(key) = profile.runtime.environment.keys().find(|key| !valid_variable(key)) {
            bail!("invalid environment variable {key:?} in the profile");
        }
        Ok(profile)
    }

    pub fn save(&self, path: &Path) -> Result<()> {
        if let Some(parent) = path.parent() {
            fs::create_dir_all(parent)?;
        }
        fs::write(path, serde_json::to_string_pretty(self)? + "\n")?;
        Ok(())
    }
}

pub fn valid_variable(name: &str) -> bool {
    let mut chars = name.chars();
    chars.next().is_some_and(|c| c.is_ascii_alphabetic() || c == '_')
        && chars.all(|c| c.is_ascii_alphanumeric() || c == '_')
}

#[cfg(test)]
mod tests {
    use std::env;

    use super::*;

    #[test]
    fn a_host_with_darling_needs_no_profile_file() {
        let root = env::temp_dir().join(format!("pomlet-profile-test-{}", std::process::id()));
        let mut environment = paths::tests::Environment::new(&root, &[]);
        environment.with_commands(&root.join("bin"), &["darling"]);

        let profile = Profile::load(&root.join("missing/profile.json")).unwrap();
        assert_eq!(profile.runtime.prefix, Some(root.join(".local/share/pomlet/prefix")));
        assert!(profile.runtime.container.is_empty() && profile.runtime.darling.is_none());
        assert_eq!(profile.runtime.mode, HostMode::Auto);
        assert!(!root.join("missing").exists());

        let path = root.join("profile.json");
        fs::write(&path, r#"{"runtime": {"environment": {"LANG": "de_DE.UTF-8"}}}"#).unwrap();
        let profile = Profile::load(&path).unwrap();
        assert_eq!(profile.runtime.prefix, Some(root.join(".local/share/pomlet/prefix")));
        assert_eq!(profile.runtime.environment["LANG"], "de_DE.UTF-8");
        assert!(profile.applications.user_bootstrap);
        drop(environment);
        fs::remove_dir_all(&root).unwrap();
    }
}
