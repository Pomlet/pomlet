//! Desktop entries and icons for the installed applications, and the package installer handler.
//!
//! Each application gets `<bundle identifier>.desktop`, the name Wayland compositors derive from
//! its app_id. Entries carry `X-Pomlet-Bundle`, so entries of removed applications are found again.

use std::collections::{BTreeMap, BTreeSet};
use std::fs;
use std::path::{Path, PathBuf};
use std::process::{Command, ExitCode};

use anyhow::{bail, Context, Result};
use freedesktop_desktop_entry::DesktopEntry;

use crate::apps::{self, Bundle, Rank};
use crate::mime;
use crate::paths;
use crate::session::{self, Session};

const BUNDLE_KEY: &str = "X-Pomlet-Bundle";
const INSTALLER_KEY: &str = "X-Pomlet-Installer";
const FORMER_BUNDLE_KEY: &str = "X-Oriel-Bundle";
const FORMER_INSTALLER_KEY: &str = "X-Oriel-Installer";
const INSTALLER_ENTRY: &str = "pomlet-installer.desktop";
pub const INSTALLER_TYPES: [&str; 3] = [mime::PACKAGE_TYPE, "application/vnd.apple.installer+xml", "application/x-apple-diskimage"];
/// The type .pkg files had before Pomlet defined its own; the installer no longer opens it.
const FORMER_PACKAGE_TYPE: &str = "application/x-xar";

fn applications() -> PathBuf {
    paths::data().join("applications")
}

fn icons() -> PathBuf {
    paths::data().join("icons/hicolor")
}

/// Desktop entry values are written unescaped, so values that would need escaping are refused.
fn plain(value: &str) -> Result<&str> {
    if value.chars().any(|c| c.is_control() || c == '\\') {
        bail!("{value:?} cannot be written to a desktop entry");
    }
    Ok(value)
}

/// The command as an Exec argument; it must need no quoting.
fn exec_command() -> Result<String> {
    let command = paths::command();
    let text = command.to_string_lossy();
    if !text.chars().all(|c| c.is_ascii_alphanumeric() || "/._+-".contains(c)) {
        bail!("the pomlet command {text:?} needs quoting in desktop entries; install it under a plain path");
    }
    Ok(text.into_owned())
}

fn category(bundle: &Bundle) -> &'static str {
    match bundle.category.as_deref().and_then(|c| c.strip_prefix("public.app-category.")) {
        Some("productivity" | "business" | "finance") => "Office;",
        Some("developer-tools") => "Development;",
        Some("graphics-design" | "photography") => "Graphics;",
        Some("education" | "reference") => "Education;",
        Some("social-networking") => "Network;",
        Some("music" | "video") => "AudioVideo;",
        Some(game) if game.ends_with("games") => "Game;",
        _ => "Utility;",
    }
}

fn write_entry(path: &Path, appid: &str, fields: &[(&str, String)]) -> Result<()> {
    let mut entry = DesktopEntry::from_appid(appid.to_owned());
    for (key, value) in fields {
        entry.add_desktop_entry((*key).to_owned(), plain(value)?.to_owned());
    }
    let staged = path.with_extension("desktop.tmp");
    fs::write(&staged, entry.to_string())?;
    fs::rename(staged, path)?;
    Ok(())
}

/// Writes PNG icons from the bundle's .icns at the sizes it contains; returns whether any exist.
fn write_icons(bundle: &Bundle) -> bool {
    bundle.icon.as_ref().is_some_and(|icon| mime::write_icns(icon, "apps", &bundle.identifier))
}

fn remove_icons(identifier: &str) {
    mime::remove_icons("apps", &format!("{identifier}.png"));
}

/// Entries written by Pomlet: (path, bundle identifier or None for the installer).
fn managed() -> Vec<(PathBuf, Option<String>)> {
    let mut found = Vec::new();
    for entry in fs::read_dir(applications()).into_iter().flatten().flatten() {
        let path = entry.path();
        if path.extension().is_none_or(|e| e != "desktop") {
            continue;
        }
        let Ok(desktop) = DesktopEntry::from_path(&path, None::<&[&str]>) else { continue };
        if let Some(bundle) = desktop.desktop_entry(BUNDLE_KEY).or_else(|| desktop.desktop_entry(FORMER_BUNDLE_KEY)) {
            found.push((path.clone(), Some(bundle.to_owned())));
        } else if desktop.desktop_entry(INSTALLER_KEY).or_else(|| desktop.desktop_entry(FORMER_INSTALLER_KEY)).is_some() {
            found.push((path.clone(), None));
        }
    }
    found
}

/// The installer entry and its file associations under the former name.
fn remove_legacy() {
    let installer = format!("{}-installer.desktop", paths::FORMER_NAME);
    let _ = fs::remove_file(applications().join(&installer));
    let _ = forget_associations(&BTreeSet::from([installer]));
}

/// The applications directories of the system data directories.
fn system_applications() -> Vec<PathBuf> {
    let dirs = std::env::var("XDG_DATA_DIRS").ok().filter(|dirs| !dirs.is_empty());
    let dirs = dirs.as_deref().unwrap_or("/usr/local/share:/usr/share");
    dirs.split(':').filter(|dir| Path::new(dir).is_absolute()).map(|dir| Path::new(dir).join("applications")).collect()
}

/// Whether a package installed the installer entry in one of the system data directories.
fn packaged_installer() -> bool {
    system_applications().iter().any(|dir| dir.join(INSTALLER_ENTRY).is_file())
}

/// MIME types that host applications, not Pomlet's entries, open.
fn native_types() -> BTreeSet<String> {
    let mut types = BTreeSet::new();
    for dir in std::iter::once(applications()).chain(system_applications()) {
        for entry in fs::read_dir(dir).into_iter().flatten().flatten() {
            let path = entry.path();
            if path.extension().is_none_or(|e| e != "desktop") {
                continue;
            }

            let Ok(desktop) = DesktopEntry::from_path(&path, None::<&[&str]>) else { continue };
            let keys = [BUNDLE_KEY, INSTALLER_KEY, FORMER_BUNDLE_KEY, FORMER_INSTALLER_KEY];
            let pomlet = keys.iter().any(|key| desktop.desktop_entry(key).is_some());
            if pomlet || desktop.desktop_entry("Hidden") == Some("true") {
                continue;
            }

            let mime_types = desktop.desktop_entry("MimeType").unwrap_or_default();
            types.extend(mime_types.split(';').filter(|mime| !mime.is_empty()).map(str::to_owned));
        }
    }
    types
}

/// The MIME types an entry advertises. Desktop entries have no handler rank and xdg-open falls
/// back to any entry that lists a type, so like Launch Services' ranking, an application takes a
/// type from host applications only when it owns it.
fn advertised(mime_types: &BTreeMap<String, Rank>, native: &BTreeSet<String>) -> Vec<String> {
    mime_types
        .iter()
        .filter(|(mime, rank)| **rank == Rank::Owner || !native.contains(*mime))
        .map(|(mime, _)| mime.clone())
        .filter(|mime| mime.chars().all(|c| c.is_ascii_graphic()))
        .collect()
}

fn write_installer(path: &Path, command: &str) -> Result<()> {
    write_entry(
        path,
        "pomlet-installer",
        &[
            ("Type", "Application".to_owned()),
            ("Name", "macOS Package Installer".to_owned()),
            ("Comment", "Install macOS applications through Pomlet".to_owned()),
            ("Exec", format!("{command} install --notify %f")),
            ("Icon", "system-software-install".to_owned()),
            ("Terminal", "false".to_owned()),
            ("NoDisplay", "true".to_owned()),
            ("MimeType", INSTALLER_TYPES.join(";") + ";"),
            (INSTALLER_KEY, "true".to_owned()),
        ],
    )
}

fn refresh() {
    if session::command_exists("update-desktop-database") {
        let _ = session::quiet(Command::new("update-desktop-database").arg(applications())).status();
    }
    if session::command_exists("gtk-update-icon-cache") && icons().join("index.theme").is_file() {
        let _ = session::quiet(Command::new("gtk-update-icon-cache").args(["-q", "-t"]).arg(icons())).status();
    }
}

/// Writes the entries of the installed applications and the installer, removes stale ones and
/// returns the applications' names.
pub fn sync(prefix: &Path) -> Result<Vec<String>> {
    let command = exec_command()?;
    fs::create_dir_all(applications())?;
    let mut current = BTreeSet::new();
    let mut names = Vec::new();
    let native = native_types();
    // The newest version of an identifier comes first; runtime demos stay off the desktop.
    let bundles: Vec<Bundle> =
        apps::installed(prefix).into_iter().filter(|bundle| !bundle.is_runtime() && current.insert(bundle.identifier.clone())).collect();
    let mut defined = mime::sync(&bundles.iter().collect::<Vec<_>>())?;
    for bundle in bundles {
        let icon = if write_icons(&bundle) { bundle.identifier.clone() } else { "application-x-executable".into() };
        let mut fields = vec![
            ("Type", "Application".to_owned()),
            ("Name", bundle.name.clone()),
            ("Comment", format!("{} for Mac through Pomlet", bundle.name)),
            ("Exec", format!("{command} open --notify --app {} %u", bundle.identifier)),
            ("Icon", icon),
            ("Terminal", "false".to_owned()),
            ("StartupWMClass", bundle.identifier.clone()),
            ("Categories", category(&bundle).to_owned()),
            (BUNDLE_KEY, bundle.identifier.clone()),
        ];
        if bundle.background_only {
            fields.push(("NoDisplay", "true".to_owned()));
        }
        let mut mime_types = advertised(&bundle.mime_types, &native);
        mime_types.extend(defined.remove(&bundle.identifier).unwrap_or_default());
        mime_types.extend(bundle.url_schemes.iter().map(|scheme| format!("x-scheme-handler/{scheme}")));
        if !mime_types.is_empty() {
            fields.push(("MimeType", mime_types.join(";") + ";"));
        }
        write_entry(&applications().join(format!("{}.desktop", bundle.identifier)), &bundle.identifier, &fields)?;
        names.push(bundle.name);
    }
    // Distribution packages ship data/pomlet-installer.desktop; a user copy would shadow it.
    let installer = applications().join(INSTALLER_ENTRY);
    if packaged_installer() {
        if managed().iter().any(|(path, bundle)| bundle.is_none() && *path == installer) {
            fs::remove_file(&installer)?;
        }
    } else {
        write_installer(&installer, &command)?;
    }
    for (path, bundle) in managed() {
        if let Some(bundle) = bundle.filter(|bundle| !current.contains(bundle)) {
            fs::remove_file(path)?;
            if apps::valid_identifier(&bundle) {
                remove_icons(&bundle);
            }
        }
    }
    remove_legacy();
    refresh();
    // Double-clicking a package opens the installer; document types keep the user's defaults.
    if session::command_exists("xdg-mime") {
        let _ = session::quiet(Command::new("xdg-mime").args(["default", INSTALLER_ENTRY]).args(INSTALLER_TYPES)).status();
    }
    forget_type_association(FORMER_PACKAGE_TYPE, INSTALLER_ENTRY)?;
    Ok(names)
}

pub fn remove() -> Result<()> {
    let mut names = BTreeSet::from([INSTALLER_ENTRY.to_owned()]);
    for (path, bundle) in managed() {
        names.extend(path.file_name().map(|name| name.to_string_lossy().into_owned()));
        fs::remove_file(&path)?;
        if let Some(bundle) = bundle.filter(|b| apps::valid_identifier(b)) {
            remove_icons(&bundle);
        }
    }
    remove_legacy();
    forget_associations(&names)?;
    mime::remove();
    refresh();
    Ok(())
}

fn association_lists() -> [PathBuf; 2] {
    [paths::config().join("mimeapps.list"), applications().join("mimeapps.list")]
}

/// Drops removed entries from the user's MIME associations; xdg-mime can set a default but not unset one.
fn forget_associations(names: &BTreeSet<String>) -> Result<()> {
    forget(names, None)
}

/// Drops one entry's associations with one type.
fn forget_type_association(mime: &str, entry: &str) -> Result<()> {
    forget(&BTreeSet::from([entry.to_owned()]), Some(mime))
}

fn forget(names: &BTreeSet<String>, only: Option<&str>) -> Result<()> {
    for path in association_lists() {
        let Ok(text) = fs::read_to_string(&path) else { continue };
        let kept = without_entries(&text, names, only);
        if kept != text {
            fs::write(&path, kept).with_context(|| format!("cannot update {}", path.display()))?;
        }
    }
    Ok(())
}

fn without_entries(text: &str, names: &BTreeSet<String>, only: Option<&str>) -> String {
    let mut kept = String::new();
    for line in text.lines() {
        let association = line
            .split_once('=')
            .filter(|_| !line.starts_with(['#', '[']))
            .filter(|(key, _)| only.is_none_or(|mime| key.trim() == mime));
        if let Some((key, value)) = association {
            let all: Vec<&str> = value.split(';').filter(|v| !v.is_empty()).collect();
            let others: Vec<&str> = all.iter().copied().filter(|v| !names.contains(v.trim())).collect();
            if others.is_empty() {
                continue;
            }

            if others.len() != all.len() {
                let end = if value.ends_with(';') { ";" } else { "" };
                kept += &format!("{key}={}{end}\n", others.join(";"));
                continue;
            }
        }
        kept += line;
        kept.push('\n');
    }
    kept
}

pub fn command(profile: &Path, remove_entries: bool) -> Result<ExitCode> {
    if remove_entries {
        remove()?;
        println!("pomlet: removed the desktop entries");
        return Ok(ExitCode::SUCCESS);
    }
    let session = Session::load(profile)?;
    if session.nothing_installed() {
        bail!("{}", session::NOTHING_INSTALLED);
    }
    let names = sync(&session.prefix().context("the container is missing; run `pomlet setup`")?)?;
    println!("pomlet: desktop entries for {}", if names.is_empty() { "no applications".into() } else { names.join(", ") });
    Ok(ExitCode::SUCCESS)
}

pub fn entries_exist() -> bool {
    let installer = BTreeSet::from([INSTALLER_ENTRY.to_owned()]);
    let associated = association_lists()
        .iter()
        .filter_map(|path| fs::read_to_string(path).ok())
        .any(|text| without_entries(&text, &installer, None) != text);
    associated || managed().iter().any(|(_, bundle)| bundle.is_some()) || mime::installed()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn removed_entries_leave_the_associations() {
        let names = BTreeSet::from(["pomlet-installer.desktop".to_owned(), "com.example.Editor.desktop".to_owned()]);
        let text = "[Default Applications]\napplication/x-xar=pomlet-installer.desktop\ntext/plain=org.gnome.TextEditor.desktop\n\n[Added Associations]\ntext/rtf=com.example.Editor.desktop;org.gnome.TextEditor.desktop;\n";
        let expected = "[Default Applications]\ntext/plain=org.gnome.TextEditor.desktop\n\n[Added Associations]\ntext/rtf=org.gnome.TextEditor.desktop;\n";
        assert_eq!(without_entries(text, &names, None), expected);
    }

    #[test]
    fn the_former_package_type_loses_only_the_installer() {
        let names = BTreeSet::from([INSTALLER_ENTRY.to_owned()]);
        let text = "[Default Applications]\napplication/x-xar=pomlet-installer.desktop\napplication/x-macos-installer-package=pomlet-installer.desktop\n";
        let expected = "[Default Applications]\napplication/x-macos-installer-package=pomlet-installer.desktop\n";
        assert_eq!(without_entries(text, &names, Some(FORMER_PACKAGE_TYPE)), expected);
    }

    #[test]
    fn host_applications_keep_types_the_application_does_not_own() {
        let mime_types = BTreeMap::from([
            ("text/html".to_owned(), Rank::Default),
            ("text/plain".to_owned(), Rank::Alternate),
            ("application/msword".to_owned(), Rank::Owner),
            ("application/rtf".to_owned(), Rank::Owner),
            ("application/x-example".to_owned(), Rank::Alternate),
        ]);
        let native = BTreeSet::from(["text/html".to_owned(), "text/plain".to_owned(), "application/rtf".to_owned()]);
        assert_eq!(advertised(&mime_types, &native), ["application/msword", "application/rtf", "application/x-example"]);
    }
}
