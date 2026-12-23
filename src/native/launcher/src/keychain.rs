//! Creates and unlocks an Pomlet-owned default keychain without exposing its secret.
//!
//! The unlock secret is generated here, stored in a private file and handed to the in-prefix
//! helper as its standard input. It is never read back, logged or passed in arguments.

use std::collections::BTreeMap;
use std::fs::{self, File, OpenOptions};
use std::io::Write;
use std::os::unix::fs::{DirBuilderExt, MetadataExt, OpenOptionsExt};
use std::path::{Path, PathBuf};
use std::process::Stdio;
use std::time::{Duration, Instant};

use anyhow::{bail, Context, Result};
use rustix::fs::{flock, FlockOperation};
use serde::Deserialize;
use sha2::{Digest, Sha256};

use crate::paths;
use crate::session::Session;

const HELPER: &str = "/usr/local/libexec/pomlet-keychain";
const NO_DEFAULT: i64 = -25307;
const PREFIX: &str = "/prefix";

#[derive(Deserialize)]
struct Status {
    status: i64,
    #[serde(default)]
    managed: bool,
    #[serde(default)]
    managed_exists: bool,
    #[serde(default)]
    default_available: bool,
}

fn identity(container: &str) -> String {
    let digest = Sha256::digest(format!("{container}\0{PREFIX}"));
    digest.iter().map(|byte| format!("{byte:02x}")).collect::<String>()[..20].to_owned()
}

fn invoke(session: &Session, environment: &BTreeMap<String, String>, action: &str, secret: Option<File>, bootstrap: Option<u32>) -> Result<Status> {
    let mut arguments: Vec<String> = Vec::new();
    if let Some(uid) = bootstrap {
        arguments.extend(["/bin/launchctl".into(), "asuser".into(), uid.to_string()]);
    }
    arguments.push("/usr/bin/env".into());
    arguments.extend(environment.iter().map(|(key, value)| format!("{key}={value}")));
    arguments.extend([HELPER.into(), action.into()]);
    let mut command = session.runtime.darling_with_input(secret.is_some(), &arguments);
    command
        .stdin(secret.map(Stdio::from).unwrap_or_else(Stdio::null))
        .stdout(Stdio::piped())
        .stderr(Stdio::null());
    let mut child = command.spawn()?;
    let deadline = Instant::now() + Duration::from_secs(20);
    while child.try_wait()?.is_none() {
        if Instant::now() > deadline {
            let _ = child.kill();
            let _ = child.wait();
            bail!("the keychain preflight timed out");
        }
        std::thread::sleep(Duration::from_millis(50));
    }
    let output = child.wait_with_output()?;
    serde_json::from_slice(&output.stdout).context("the keychain helper is missing or returned no valid status")
}

fn open_secret(path: &Path) -> Result<File> {
    let file = OpenOptions::new().read(true).custom_flags(libc::O_NOFOLLOW).open(path)?;
    let metadata = file.metadata()?;
    if !metadata.is_file()
        || metadata.uid() != rustix::process::getuid().as_raw()
        || metadata.mode() & 0o7777 != 0o600
        || metadata.len() != 64
    {
        bail!("the managed keychain unlock file has invalid ownership or permissions");
    }
    Ok(file)
}

fn secret_action(session: &Session, environment: &BTreeMap<String, String>, action: &str, secret: &Path, bootstrap: Option<u32>) -> Result<()> {
    let result = invoke(session, environment, action, Some(open_secret(secret)?), bootstrap)?;
    if result.status != 0 || !result.managed || !result.default_available {
        bail!("keychain {action} failed (status {})", result.status);
    }
    Ok(())
}

fn state() -> PathBuf {
    paths::state().join("keychain")
}

/// Before a launch: creates or unlocks the managed keychain. Failing to unlock one that exists stops
/// the launch; failing to create one only costs applications their sign-in.
pub fn prepare(session: &Session, environment: &BTreeMap<String, String>, bootstrap: Option<u32>) -> Result<()> {
    let provisioned = state().join(format!("{}.unlock", identity(&session.keychain_name()))).exists();
    match ensure(session, environment, bootstrap) {
        Err(error) if !provisioned => {
            eprintln!("pomlet: keychain setup failed ({error:#}); applications will not keep their sign-in");
            Ok(())
        }
        result => result,
    }
}

/// Leaves an existing default keychain alone and manages only one provisioned here.
pub fn ensure(session: &Session, environment: &BTreeMap<String, String>, bootstrap: Option<u32>) -> Result<()> {
    let state = state();
    fs::DirBuilder::new().recursive(true).mode(0o700).create(&state)?;
    let metadata = fs::symlink_metadata(&state)?;
    if !metadata.is_dir() || metadata.uid() != rustix::process::getuid().as_raw() || metadata.mode() & 0o7777 != 0o700 {
        bail!("the managed keychain state directory must be private");
    }
    let identity = identity(&session.keychain_name());
    let secret = state.join(format!("{identity}.unlock"));
    let lock = OpenOptions::new()
        .read(true)
        .write(true)
        .create(true)
        .mode(0o600)
        .custom_flags(libc::O_NOFOLLOW)
        .open(state.join(format!("{identity}.lock")))?;
    flock(&lock, FlockOperation::LockExclusive)?;

    let current = invoke(session, environment, "status", None, bootstrap)?;
    if current.status == 0 && current.default_available {
        if !current.managed || !secret.exists() {
            return Ok(());
        }
    } else if current.status == NO_DEFAULT && current.managed_exists && secret.exists() {
        // The prefix lost its default keychain setting; unlocking with the secret makes the managed keychain the
        // default again.
    } else if current.status == NO_DEFAULT {
        if current.managed_exists || secret.exists() {
            bail!("managed keychain state already exists; refusing to replace it");
        }
        let mut bytes = [0u8; 32];
        getrandom::fill(&mut bytes).map_err(|error| anyhow::anyhow!("no random source: {error}"))?;
        let mut file = OpenOptions::new().write(true).create_new(true).mode(0o600).custom_flags(libc::O_NOFOLLOW).open(&secret)?;
        file.write_all(bytes.iter().map(|byte| format!("{byte:02x}")).collect::<String>().as_bytes())?;
        file.sync_all()?;
        // The identity stays on failure; an existing unlock file is never rotated.
        secret_action(session, environment, "create", &secret, bootstrap)?;
    } else {
        bail!("cannot query the default keychain (status {})", current.status);
    }
    secret_action(session, environment, "unlock", &secret, bootstrap)?;
    Ok(())
}
