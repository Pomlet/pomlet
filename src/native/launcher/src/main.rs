//! Installs and runs macOS applications on Linux through Oriel's Darling runtime.
//!
//! `oriel open` starts the runtime container,
//! the native WebKit, sign-in and keychain-key helpers, and the application,
//! and supervises them until it exits. No account data is read or logged.

mod apps;
mod container;
mod desktop;
mod helpers;
mod install;
mod keychain;
mod paths;
mod profile;
mod session;
mod setup;

use std::path::PathBuf;
use std::process::ExitCode;

use clap::{Parser, Subcommand};

#[derive(Parser)]
#[command(name = "oriel", version, about)]
struct Cli {
    /// Profile to use instead of ~/.config/oriel/word.json.
    #[arg(long, global = true, hide = true, env = "ORIEL_TEST_PROFILE")]
    profile: Option<PathBuf>,

    #[command(subcommand)]
    command: Command,
}

#[derive(Subcommand)]
enum Command {
    /// Start an application, optionally opening FILE in it.
    #[command(alias = "run")]
    Open {
        /// Bundle identifier or name, such as com.microsoft.Word or Word.
        #[arg(long)]
        app: Option<String>,
        file: Option<PathBuf>,
    },
    /// Quit a running application, or all of them.
    Stop {
        #[arg(long)]
        app: Option<String>,
    },
    /// Show the installed and running applications and the container.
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
    /// Add the installed applications and the package installer to the desktop.
    Desktop {
        #[arg(long)]
        remove: bool,
    },
    /// Remove the container, desktop entries and profile.
    Uninstall {
        /// Do not ask for confirmation.
        #[arg(long)]
        yes: bool,
        /// Also remove the prefix volume with the applications and all Oriel state, including the keychain.
        #[arg(long)]
        purge: bool,
    },
}

fn main() -> ExitCode {
    let cli = Cli::parse();
    let _ = rustix::process::setrlimit(
        rustix::process::Resource::Core,
        rustix::process::Rlimit { current: Some(0), maximum: Some(0) },
    );
    let profile = cli.profile.unwrap_or_else(paths::profile);
    let result = match cli.command {
        Command::Open { app, file } => session::open(&profile, app.as_deref(), file.as_deref()),
        Command::Stop { app } => session::stop(&profile, app.as_deref()),
        Command::Status => session::status(&profile),
        Command::Doctor => setup::doctor(&profile),
        Command::Setup(args) => setup::setup(&profile, &args),
        Command::Install { package, notify } => install::install(&profile, &package, notify),
        Command::Desktop { remove } => desktop::command(&profile, remove),
        Command::Uninstall { yes, purge } => setup::uninstall(&profile, yes, purge),
    };
    match result {
        Ok(code) => code,
        Err(error) => {
            eprintln!("oriel: {error:#}");
            ExitCode::from(2)
        }
    }
}
