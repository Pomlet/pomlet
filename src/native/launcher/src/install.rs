//! Installing macOS packages (.pkg) and disk images (.dmg) into the prefix.

use std::collections::BTreeSet;
use std::fs;
use std::path::Path;
use std::process::{ExitCode, Stdio};

use anyhow::{bail, Context, Result};
use notify_rust::{Notification, NotificationHandle, Timeout};

use crate::apps;
use crate::container::{self, Runtime};
use crate::desktop;
use crate::session::{self, Session};
use crate::setup;

const STAGING: &str = "/private/tmp/pomlet-install";

/// Progress as one desktop notification that is updated in place; silent without a daemon.
struct Progress {
    handle: Option<NotificationHandle>,
}

impl Progress {
    fn start(enabled: bool, package: &str) -> Progress {
        let handle = enabled.then(|| {
            Notification::new()
                .appname("Pomlet")
                .summary(&format!("Installing {package}"))
                .body("This can take a few minutes.")
                .icon("system-software-install")
                .timeout(Timeout::Never)
                .show()
                .ok()
        });
        Progress { handle: handle.flatten() }
    }

    fn finish(self, summary: &str, body: &str, icon: &str) {
        if let Some(mut handle) = self.handle {
            handle.summary(summary).body(body).icon(icon).timeout(Timeout::Milliseconds(15000));
            let _ = handle.update();
        }
    }
}

fn installed_versions(prefix: &Path) -> BTreeSet<(String, String)> {
    apps::installed(prefix).into_iter().map(|bundle| (bundle.identifier, bundle.version)).collect()
}

/// Copies the file into the prefix, where Darling's tools can read it, and runs ACTION on its
/// Darling path.
fn staged<T>(runtime: &Runtime, file: &Path, action: impl FnOnce(&str) -> Result<T>) -> Result<T> {
    let name = file.file_name().context("the package has no file name")?.to_string_lossy().into_owned();
    if name.contains('/') || name.starts_with('.') {
        bail!("unsupported package name {name:?}");
    }
    let staging = runtime.shared_directory(STAGING)?;
    fs::create_dir_all(&staging)?;
    let target = staging.join(&name);
    fs::copy(file, &target).with_context(|| format!("cannot copy {} into the prefix", file.display()))?;
    let result = action(&format!("{STAGING}/{name}"));
    let _ = fs::remove_file(target);
    result
}

fn install_package(container: &Runtime, package: &str) -> Result<()> {
    container::run(container.darling(["/usr/sbin/installer", "-pkg", package, "-target", "/"]).stdin(Stdio::null()))
}

/// Attaches the image, copies its applications to /Applications and installs its packages.
fn install_image(container: &Runtime, image: &str) -> Result<()> {
    let mount = format!("/private/tmp/pomlet-mount-{}", std::process::id());
    container::run(
        container
            .darling(["/usr/bin/hdiutil", "attach", "-nobrowse", "-readonly", "-mountpoint", &mount, image])
            .stdin(Stdio::null())
            .stdout(Stdio::null()),
    )?;
    let result = (|| {
        let listing = container::output(container.darling(["/bin/ls", "-1", &mount]).stdin(Stdio::null()))?;
        let mut found = false;
        for item in listing.lines().filter(|item| !item.is_empty() && !item.contains('/')) {
            let source = format!("{mount}/{item}");
            if item.ends_with(".app") {
                container::run(&mut container.darling(["/bin/rm", "-rf", &format!("/Applications/{item}")]))?;
                container::run(&mut container.darling(["/bin/cp", "-R", &source, "/Applications/"]))?;
                found = true;
            } else if item.ends_with(".pkg") || item.ends_with(".mpkg") {
                install_package(container, &source)?;
                found = true;
            }
        }
        if !found {
            bail!("the disk image contains no application or package");
        }
        Ok(())
    })();
    let _ = container::run(container.darling(["/usr/bin/hdiutil", "detach", &mount]).stdin(Stdio::null()).stdout(Stdio::null()));
    result
}

fn run(profile: &Path, package: &Path) -> Result<Vec<String>> {
    // Without a profile, a host with Darling installed takes the default one, and Darling's first run
    // below creates the prefix. Other hosts get the container runtime set up.
    if !profile.exists() && !session::command_exists("darling") {
        let _ = setup::setup(profile, &setup::SetupArgs::defaults())?;
    }
    let session = Session::load(profile)?;
    let created = match &session.runtime {
        Runtime::Host(host) if !host.prefix.exists() => Some(host.prefix.clone()),
        _ => None,
    };
    // Darling creates the prefix itself, but not the directories above it.
    if let Some(parent) = created.as_deref().and_then(Path::parent) {
        fs::create_dir_all(parent)?;
    }
    session.runtime.start()?;
    let prefix = session.prefix()?;
    if let Some(created) = created {
        eprintln!("pomlet: created the Darling prefix {}", created.display());
    }
    let before = installed_versions(&prefix);
    let extension = package.extension().map(|e| e.to_string_lossy().to_ascii_lowercase()).unwrap_or_default();
    let installed = match extension.as_str() {
        "pkg" | "mpkg" => staged(&session.runtime, package, |path| install_package(&session.runtime, path)),
        "dmg" => staged(&session.runtime, package, |path| install_image(&session.runtime, path)),
        _ => bail!("{} is neither a .pkg nor a .dmg", package.display()),
    };
    // A failing package script can still leave applications behind; they get their entries too.
    desktop::sync(&prefix)?;
    let changed: Vec<String> = apps::installed(&prefix)
        .into_iter()
        .filter(|bundle| !bundle.is_runtime() && !before.contains(&(bundle.identifier.clone(), bundle.version.clone())))
        .map(|bundle| if bundle.version.is_empty() { bundle.name } else { format!("{} {}", bundle.name, bundle.version) })
        .collect();
    match installed {
        Ok(()) => Ok(changed),
        Err(error) if changed.is_empty() => Err(error),
        Err(error) => Err(error.context(format!("the package installed {} but failed afterwards", changed.join(", ")))),
    }
}

pub fn install(profile: &Path, package: &Path, notify: bool) -> Result<ExitCode> {
    let package = package.canonicalize().with_context(|| format!("cannot open {}", package.display()))?;
    let name = package.file_name().unwrap_or_default().to_string_lossy().into_owned();
    let progress = Progress::start(notify, &name);
    match run(profile, &package) {
        Ok(changed) => {
            let body = if changed.is_empty() {
                "No application changed; the installed versions are current.".to_owned()
            } else {
                format!("{}. Open them from the application menu or with `pomlet open --app NAME`.", changed.join(", "))
            };
            println!("pomlet: installed {name}: {body}");
            progress.finish(&format!("Installed {name}"), &body, "system-software-install");
            Ok(ExitCode::SUCCESS)
        }
        Err(error) => {
            progress.finish(&format!("Could not install {name}"), &format!("{error:#}"), "dialog-error");
            Err(error)
        }
    }
}
