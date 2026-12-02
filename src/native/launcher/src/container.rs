//! Where the Darling runtime runs: the Podman container that holds it and its prefix volume, or the
//! host, with Darling installed there and a prefix directory.

use std::env;
use std::fs;
use std::os::unix::fs::MetadataExt;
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

/// Darling installed on the host, running a prefix directory.
pub struct Host {
    pub darling: PathBuf,
    pub prefix: PathBuf,
}

impl Host {
    /// `darling` for this prefix. Darling installed setuid root runs in namespaces of its own; any
    /// other install runs in a user namespace of this user's.
    pub fn command(&self) -> Command {
        let mut command = Command::new(&self.darling);
        command.env("DPREFIX", &self.prefix);
        if !self.setuid_root() && env::var_os("DARLING_NONROOT").is_none() {
            command.env("DARLING_ROOTLESS", "1");
        }
        command
    }

    /// Darling's first process; Darling removes a stale file itself, and a missing process means
    /// the runtime is stopped.
    fn init_pid(&self) -> Option<i32> {
        fs::read_to_string(self.prefix.join(".init.pid")).ok()?.trim().parse().ok()
    }

    fn program(&self) -> Option<PathBuf> {
        if self.darling.components().count() > 1 { Some(self.darling.clone()) } else { crate::session::find_command(&self.darling.to_string_lossy()) }
    }

    fn setuid_root(&self) -> bool {
        self.program().and_then(|program| fs::metadata(program).ok()).is_some_and(|metadata| metadata.uid() == 0 && metadata.mode() & 0o4000 != 0)
    }

    /// Whether a server of another Darling build runs this prefix. Darling keeps
    /// its server until `darling shutdown`, so after an update new processes would join the old one.
    pub fn server_outdated(&self) -> bool {
        let Some(pid) = self.init_pid() else { return false };
        let Some(server) = self.program().and_then(|program| program.canonicalize().ok()).map(|program| program.with_file_name("darlingserver")) else { return false };
        match (fs::metadata(format!("/proc/{pid}/exe")), fs::metadata(server)) {
            (Ok(running), Ok(installed)) => (running.dev(), running.ino()) != (installed.dev(), installed.ino()),
            _ => false,
        }
    }

    pub fn running(&self) -> bool {
        self.init_pid().is_some_and(|pid| Path::new(&format!("/proc/{pid}")).exists())
    }

    pub fn shutdown(&self) -> Result<()> {
        run(self.command().arg("shutdown").stdin(Stdio::null()).stdout(Stdio::null()))
    }
}

pub enum Runtime {
    Container(Container),
    Host(Host),
}

/// The processes of one running runtime.
#[derive(PartialEq)]
pub enum Group {
    /// Darling adds its own PID namespace inside the container, so membership comes from the cgroup.
    Cgroup(String),
    /// On the host, Darling's processes share the mount namespace of its server.
    MountNamespace(PathBuf),
}

impl Group {
    pub fn contains(&self, pid: i32) -> bool {
        match self {
            Group::Cgroup(cgroup) => fs::read_to_string(format!("/proc/{pid}/cgroup")).is_ok_and(|own| own == *cgroup),
            Group::MountNamespace(namespace) => fs::read_link(format!("/proc/{pid}/ns/mnt")).is_ok_and(|own| own == *namespace),
        }
    }
}

impl Runtime {
    /// The container name, or the prefix directory: what tells this runtime's keychain apart.
    pub fn name(&self) -> String {
        match self {
            Runtime::Container(container) => container.name.clone(),
            Runtime::Host(host) => host.prefix.display().to_string(),
        }
    }

    /// A host path of Darling's root. A host prefix is only the upper layer of Darling's overlay,
    /// which is mounted in its server's namespace alone, over the read-only system root that holds
    /// the runtime and the applications built into it; Darling starts to provide it.
    pub fn prefix(&self) -> Result<PathBuf> {
        match self {
            Runtime::Container(container) => container.prefix(),
            Runtime::Host(host) => {
                if !host.running() {
                    run(self.darling(["/usr/bin/true"]).stdin(Stdio::null()).stdout(Stdio::null()))?;
                }
                let pid = host.init_pid().context("Darling did not start")?;
                Ok(Path::new(&format!("/proc/{pid}/root")).join(host.prefix.canonicalize()?.strip_prefix("/")?))
            }
        }
    }

    /// Darling on the host starts with the first command.
    pub fn start(&self) -> Result<()> {
        match self {
            Runtime::Container(container) => container.start(),
            Runtime::Host(_) => Ok(()),
        }
    }

    pub fn running(&self) -> Result<bool> {
        Ok(self.group()?.is_some())
    }

    pub fn group(&self) -> Result<Option<Group>> {
        match self {
            Runtime::Container(container) => {
                let info = container.info()?;
                if info.state.pid == 0 {
                    return Ok(None);
                }
                let cgroup = fs::read_to_string(format!("/proc/{}/cgroup", info.state.pid))?;
                if !cgroup.contains(&info.id) {
                    bail!("the container has no cgroup of its own");
                }
                Ok(Some(Group::Cgroup(cgroup)))
            }
            Runtime::Host(host) => {
                let Some(pid) = host.init_pid() else { return Ok(None) };
                match fs::read_link(format!("/proc/{pid}/ns/mnt")) {
                    Ok(namespace) => Ok(Some(Group::MountNamespace(namespace))),
                    Err(error) if error.kind() == std::io::ErrorKind::NotFound => Ok(None),
                    Err(error) => Err(error).context("cannot inspect the Darling server; Pomlet supports a rootless host Darling only"),
                }
            }
        }
    }

    /// Creates the directory Darling's processes see at PATH, and returns a host path of it where
    /// they find what this user binds. On the host, a socket bound in the prefix directory itself
    /// is not the one a Darling process connects to, and Darling's root creates directories the
    /// system root left read-only.
    pub fn shared_directory(&self, path: &str) -> Result<PathBuf> {
        if let Runtime::Host(_) = self {
            run(self.darling(["/bin/mkdir", "-p", path]).stdout(Stdio::null()))?;
        }
        Ok(self.prefix()?.join(path.trim_start_matches('/')))
    }

    /// The path at which native libraries that Darling programs load, such as libdbus, find the
    /// file Darling's processes see at PATH.
    pub fn native_path(&self, path: &str) -> Result<PathBuf> {
        let relative = path.trim_start_matches('/');
        Ok(match self {
            Runtime::Container(_) => Path::new("/prefix").join(relative),
            Runtime::Host(host) => host.prefix.canonicalize()?.join(relative),
        })
    }

    /// `darling shell`, followed by the arguments.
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
        match self {
            Runtime::Container(container) => container.darling_with_input(input, arguments),
            Runtime::Host(host) => {
                let mut command = host.command();
                command.arg("shell").args(arguments);
                command
            }
        }
    }

    /// The Darling path of a host file.
    pub fn darling_path(&self, host_path: &Path) -> Result<String> {
        match self {
            Runtime::Container(container) => container.darling_path(host_path),
            Runtime::Host(host) => {
                let file = host_path.canonicalize().with_context(|| format!("cannot open {}", host_path.display()))?;
                if !file.is_file() {
                    bail!("{} is not a file", file.display());
                }
                Ok(match file.strip_prefix(host.prefix.canonicalize()?) {
                    Ok(relative) => format!("/{}", relative.display()),
                    Err(_) => format!("{SYSTEM_ROOT}{}", file.display()),
                })
            }
        }
    }
}

impl Container {
    pub fn info(&self) -> Result<Info> {
        // The container environment may contain secrets, so only these fields are retrieved.
        let template = r#"{"State":{"Pid":{{.State.Pid}},"Running":{{.State.Running}}},"Id":{{json .ID}},"Mounts":{{json .Mounts}},"HostConfig":{"NanoCpus":{{.HostConfig.NanoCpus}},"Memory":{{.HostConfig.Memory}}}}"#;
        let text = output(podman().args(["inspect", "--format", template, &self.name]))
            .with_context(|| format!("container {} does not exist; run `pomlet setup`", self.name))?;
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

    /// `darling shell` inside the container, forwarding standard input when INPUT is set.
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
        bail!("{} is outside the directories shared with the container; rerun `pomlet setup`", host.display())
    }
}
