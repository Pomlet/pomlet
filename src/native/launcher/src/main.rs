//! Installs and runs macOS applications on Linux through Pomlet's Darling runtime.
//!
//! `pomlet open` starts the runtime container,
//! the native WebKit, sign-in and keychain-key helpers, and the application,
//! and supervises them until it exits. No account data is read or logged.

mod apps;
mod bus;
mod container;
mod desktop;
mod helpers;
mod install;
mod keychain;
mod mime;
mod paths;
mod profile;
mod session;
mod setup;
mod shared;

use std::ffi::OsString;
use std::path::PathBuf;
use std::process::ExitCode;

use clap::{Parser, Subcommand};

use session::Opened;

#[derive(Parser)]
#[command(name = "pomlet", version, about)]
struct Cli {
    /// Profile to use instead of ~/.config/pomlet/profile.json.
    #[arg(long, global = true, hide = true, env = "POMLET_TEST_PROFILE")]
    profile: Option<PathBuf>,

    #[command(subcommand)]
    command: Command,
}

#[derive(Subcommand)]
enum Command {
    /// Start an application, optionally opening a file or a URL of its schemes in it.
    #[command(alias = "run")]
    Open {
        /// Bundle identifier, name or path, such as com.example.App, App or "/Applications/App.app".
        #[arg(long)]
        app: Option<String>,
        #[arg(value_name = "FILE|URL")]
        item: Option<OsString>,
        /// Report a failure to open as a desktop notification.
        #[arg(long)]
        notify: bool,
    },
    /// Quit a running application, or all of them.
    Stop {
        #[arg(long)]
        app: Option<String>,
    },
    /// List the installed applications.
    List,
    /// Show the running applications and the runtime.
    Status,
    /// Check the installation.
    Doctor,
    /// Create the runtime container.
    Setup(setup::SetupArgs),
    /// Install a macOS .pkg or .dmg and add its applications to the desktop.
    Install {
        package: PathBuf,
        /// Report progress as desktop notifications.
        #[arg(long)]
        notify: bool,
    },
    /// Delete an installed application and its desktop entries.
    Remove {
        /// Bundle identifier, name or path, as for open.
        app: String,
    },
}

fn main() -> ExitCode {
    let cli = Cli::parse();
    let _ = rustix::process::setrlimit(
        rustix::process::Resource::Core,
        rustix::process::Rlimit { current: Some(0), maximum: Some(0) },
    );
    let profile = cli.profile.unwrap_or_else(|| {
        paths::migrate_legacy();
        setup::migrate_legacy_prefix(&paths::profile());
        paths::profile()
    });
    let failed_to_open = match &cli.command {
        Command::Open { app, notify: true, .. } => Some(app.clone().unwrap_or_else(|| "the application".into())),
        _ => None,
    };
    let result = match cli.command {
        Command::Open { app, item, .. } => session::open(&profile, app.as_deref(), item.as_deref().map(Opened::parse).as_ref()),
        Command::Stop { app } => session::stop(&profile, app.as_deref()),
        Command::List => session::list(&profile),
        Command::Status => session::status(&profile),
        Command::Doctor => setup::doctor(&profile),
        Command::Setup(args) => setup::setup(&profile, &args),
        Command::Install { package, notify } => install::install(&profile, &package, notify),
        Command::Remove { app } => session::remove(&profile, &app),
    };
    match result {
        Ok(code) => code,
        Err(error) => {
            eprintln!("pomlet: {error:#}");
            if let Some(app) = failed_to_open {
                notify_failure(&format!("Could not open {app}"), &format!("{error:#}"));
            }
            ExitCode::from(2)
        }
    }
}

/// Shows an error where a launch from the application menu, which has no terminal, can see it;
/// silent without a notification daemon.
fn notify_failure(summary: &str, body: &str) {
    let _ = notify_rust::Notification::new().appname("Pomlet").summary(summary).body(body).icon("dialog-error").show();
}
