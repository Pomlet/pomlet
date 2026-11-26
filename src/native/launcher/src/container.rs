//! The Podman container that holds the Darling runtime and its prefix volume.

use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};

use anyhow::{bail, Context, Result};
use serde::Deserialize;

use crate::paths;

/// Darling exposes the container's root filesystem here.
pub const SYSTEM_ROOT: &str = "/Volumes/SystemRoot";

#[derive(Deserialize)]
#[serde(rename_all = "PascalCase")]
pub struct Info {
    pub state: State,
    pub id: String,
    pub mounts: Vec<Mount>,
    pub host_config: HostConfig,
}

#[derive(Deserialize)]
#[serde(rename_all = "PascalCase")]
pub struct State {
    pub pid: u32,
    pub running: bool,
}

#[derive(Deserialize)]
#[serde(rename_all = "PascalCase")]
pub struct Mount {
    pub name: Option<String>,
    pub source: PathBuf,
    pub destination: PathBuf,
}

#[derive(Deserialize)]
#[serde(rename_all = "PascalCase")]
pub struct HostConfig {
    pub nano_cpus: u64,
    pub memory: u64,
}

pub fn podman() -> Command {
    Command::new("podman")
}

pub fn run(command: &mut Command) -> Result<()> {
    let status = command.status().with_context(|| format!("cannot run {:?}", command.get_program()))?;
    if !status.success() {
        bail!("{} failed with {status}", describe(command));
    }
    Ok(())
}

pub fn output(command: &mut Command) -> Result<String> {
    let result = command
        .stderr(Stdio::inherit())
        .output()
        .with_context(|| format!("cannot run {:?}", command.get_program()))?;
    if !result.status.success() {
        bail!("{} failed with {}", describe(command), result.status);
    }
    Ok(String::from_utf8(result.stdout)?)
}

fn describe(command: &Command) -> String {
    let arguments: Vec<_> = command.get_args().take(2).map(|a| a.to_string_lossy()).collect();
    format!("{} {}", command.get_program().to_string_lossy(), arguments.join(" "))
}

pub fn exists(name: &str) -> bool {
    podman().args(["container", "exists", name]).status().is_ok_and(|s| s.success())
}

pub struct Container {
    pub name: String,
}

impl Container {
    pub fn info(&self) -> Result<Info> {
        // The container environment may contain secrets, so only these fields are retrieved.
        let template = r#"{"State":{"Pid":{{.State.Pid}},"Running":{{.State.Running}}},"Id":{{json .ID}},"Mounts":{{json .Mounts}},"HostConfig":{"NanoCpus":{{.HostConfig.NanoCpus}},"Memory":{{.HostConfig.Memory}}}}"#;
        let text = output(podman().args(["inspect", "--format", template, &self.name]))
            .with_context(|| format!("container {} does not exist; run `oriel setup`", self.name))?;
        Ok(serde_json::from_str(&text)?)
    }

    pub fn prefix(&self) -> Result<PathBuf> {
        self.info()?
            .mounts
            .into_iter()
            .find(|mount| mount.destination == Path::new("/prefix"))
            .map(|mount| mount.source)
            .context("the container has no prefix volume")
    }

    pub fn start(&self) -> Result<()> {
        if !self.info()?.state.running {
            std::fs::create_dir_all(paths::wayland_share())?;
            run(podman().args(["start", &self.name]).stdout(Stdio::null()))?;
        }
        Ok(())
    }

    /// `darling shell` inside the container, followed by the arguments.
    pub fn darling<I, S>(&self, arguments: I) -> Command
    where
        I: IntoIterator<Item = S>,
        S: AsRef<std::ffi::OsStr>,
    {
        self.darling_with_input(false, arguments)
    }

    /// `darling shell`, forwarding standard input when INPUT is set.
    pub fn darling_with_input<I, S>(&self, input: bool, arguments: I) -> Command
    where
        I: IntoIterator<Item = S>,
        S: AsRef<std::ffi::OsStr>,
    {
        let mut command = podman();
        command.arg("exec");
        if input {
            command.arg("-i");
        }
        command
            .args(["-e", "DPREFIX=/prefix", "-e", "DARLING_NOOVERLAYFS=1", &self.name, "darling", "shell"])
            .args(arguments);
        command
    }

    /// The Darling path of a host file: inside a shared host directory or the prefix.
    pub fn darling_path(&self, host: &Path) -> Result<String> {
        let host = host.canonicalize().with_context(|| format!("cannot open {}", host.display()))?;
        if !host.is_file() {
            bail!("{} is not a file", host.display());
        }
        let info = self.info()?;
        for mount in &info.mounts {
            if mount.destination != Path::new("/prefix") {
                if let Ok(relative) = host.strip_prefix(&mount.source) {
                    return Ok(format!("{SYSTEM_ROOT}{}", mount.destination.join(relative).display()));
                }
            }
        }
        if let Some(prefix) = info.mounts.iter().find(|m| m.destination == Path::new("/prefix")) {
            if let Ok(relative) = host.strip_prefix(&prefix.source) {
                return Ok(format!("/{}", relative.display()));
            }
        }
        bail!("{} is outside the directories shared with the container; rerun `oriel setup`", host.display())
    }
}
