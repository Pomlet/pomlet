//! Application bundles installed in the prefix's /Applications.

use std::cmp::Ordering;
use std::collections::BTreeSet;
use std::fs;
use std::path::{Path, PathBuf};

use anyhow::{bail, Context, Result};
use plist::{Dictionary, Value};

pub struct Bundle {
    /// The Darling path, such as `/Applications/Microsoft Word.app`.
    pub path: String,
    pub identifier: String,
    pub name: String,
    pub executable: String,
    pub version: String,
    pub icon: Option<PathBuf>,
    pub category: Option<String>,
    /// MIME types of the documents the application opens.
    pub mime_types: BTreeSet<String>,
    pub extensions: BTreeSet<String>,
    /// LSBackgroundOnly: the application never shows a user interface.
    pub background_only: bool,
}

/// Bundle identifiers are reverse-DNS names; anything else is not used in file names or commands.
pub fn valid_identifier(identifier: &str) -> bool {
    !identifier.is_empty()
        && !identifier.starts_with('.')
        && identifier.chars().all(|c| c.is_ascii_alphanumeric() || c == '.' || c == '-')
}

impl Bundle {
    fn read(prefix: &Path, host: PathBuf) -> Result<Bundle> {
        let info = Value::from_file(host.join("Contents/Info.plist"))?;
        let info = info.as_dictionary().context("Info.plist is not a dictionary")?;
        let string = |key: &str| info.get(key).and_then(Value::as_string).map(str::to_owned);
        let identifier = string("CFBundleIdentifier").filter(|id| valid_identifier(id)).context("invalid CFBundleIdentifier")?;
        let executable = string("CFBundleExecutable")
            .filter(|name| !name.is_empty() && !name.contains('/'))
            .context("invalid CFBundleExecutable")?;
        if !host.join("Contents/MacOS").join(&executable).is_file() {
            bail!("the executable is missing");
        }
        let name = string("CFBundleDisplayName")
            .or_else(|| string("CFBundleName"))
            .unwrap_or_else(|| host.file_stem().unwrap_or_default().to_string_lossy().into_owned());
        let icon = string("CFBundleIconFile").map(|file| {
            let file = host.join("Contents/Resources").join(file);
            if file.extension().is_some() { file } else { file.with_extension("icns") }
        });
        let (mime_types, extensions) = document_types(info);
        Ok(Bundle {
            path: format!("/{}", host.strip_prefix(prefix)?.display()),
            identifier,
            name,
            executable,
            version: string("CFBundleShortVersionString").unwrap_or_default(),
            icon: icon.filter(|path| path.is_file()),
            category: string("LSApplicationCategoryType"),
            mime_types,
            extensions,
            background_only: info.get("LSBackgroundOnly").is_some_and(truthy),
        })
    }

    pub fn executable_path(&self) -> String {
        format!("{}/Contents/MacOS/{}", self.path, self.executable)
    }

    /// Applications that come with the Darling runtime image.
    pub fn is_runtime(&self) -> bool {
        self.identifier.starts_with("org.darlinghq.")
    }
}

/// The MIME types and extensions of CFBundleDocumentTypes, using the bundle's type declarations
/// first and the shared extension table second.
fn document_types(info: &Dictionary) -> (BTreeSet<String>, BTreeSet<String>) {
    let mut declared = Vec::new();
    for key in ["UTExportedTypeDeclarations", "UTImportedTypeDeclarations"] {
        for declaration in info.get(key).and_then(Value::as_array).into_iter().flatten() {
            let Some(declaration) = declaration.as_dictionary() else { continue };
            let Some(identifier) = declaration.get("UTTypeIdentifier").and_then(Value::as_string) else { continue };
            let tags = declaration.get("UTTypeTagSpecification").and_then(Value::as_dictionary);
            for mime in tags.and_then(|tags| tags.get("public.mime-type")).map(strings).unwrap_or_default() {
                declared.push((identifier.to_owned(), mime));
            }
        }
    }

    let mut mime_types = BTreeSet::new();
    let mut extensions = BTreeSet::new();
    for kind in info.get("CFBundleDocumentTypes").and_then(Value::as_array).into_iter().flatten() {
        let Some(kind) = kind.as_dictionary() else { continue };
        mime_types.extend(kind.get("CFBundleTypeMIMETypes").map(strings).unwrap_or_default());
        for content in kind.get("LSItemContentTypes").map(strings).unwrap_or_default() {
            mime_types.extend(declared.iter().filter(|(id, _)| *id == content).map(|(_, mime)| mime.clone()));
        }
        for extension in kind.get("CFBundleTypeExtensions").map(strings).unwrap_or_default() {
            let extension = extension.to_ascii_lowercase();
            if extension == "*" || extension.is_empty() {
                continue;
            }
            mime_types.extend(mime_guess::from_ext(&extension).iter().map(|mime| mime.essence_str().to_owned()));
            extensions.insert(extension);
        }
    }
    mime_types.retain(|mime| mime.contains('/') && !mime.contains(';') && mime != "application/octet-stream");
    (mime_types, extensions)
}

/// Info.plist Booleans also appear as strings and integers.
fn truthy(value: &Value) -> bool {
    match value {
        Value::Boolean(flag) => *flag,
        Value::Integer(number) => number.as_signed().is_some_and(|n| n != 0),
        Value::String(text) => ["1", "yes", "true"].iter().any(|t| text.eq_ignore_ascii_case(t)),
        _ => false,
    }
}

fn strings(value: &Value) -> Vec<String> {
    match value {
        Value::String(single) => vec![single.clone()],
        Value::Array(items) => items.iter().filter_map(Value::as_string).map(str::to_owned).collect(),
        _ => Vec::new(),
    }
}

/// The application bundles directly in /Applications, newest version first per identifier.
pub fn installed(prefix: &Path) -> Vec<Bundle> {
    let mut bundles: Vec<Bundle> = fs::read_dir(prefix.join("Applications"))
        .into_iter()
        .flatten()
        .flatten()
        .map(|entry| entry.path())
        .filter(|path| path.extension().is_some_and(|e| e == "app") && path.is_dir())
        .filter_map(|path| Bundle::read(prefix, path).ok())
        .collect();
    bundles.sort_by(|a, b| a.identifier.cmp(&b.identifier).then_with(|| compare_versions(&b.version, &a.version)));
    bundles
}

pub fn compare_versions(a: &str, b: &str) -> Ordering {
    let parts = |v: &str| v.split('.').map(|part| part.parse::<u64>().unwrap_or(0)).collect::<Vec<_>>();
    parts(a).cmp(&parts(b))
}

/// The newest bundle whose identifier or name matches, ignoring case.
pub fn find(prefix: &Path, query: &str) -> Result<Bundle> {
    let matches = |bundle: &Bundle| {
        bundle.identifier.eq_ignore_ascii_case(query)
            || bundle.name.eq_ignore_ascii_case(query)
            || bundle.identifier.rsplit('.').next().is_some_and(|last| last.eq_ignore_ascii_case(query))
    };
    installed(prefix)
        .into_iter()
        .find(matches)
        .with_context(|| format!("no installed application matches {query:?}; see `oriel status`"))
}

/// The application for a document: one that declares its extension, preferring Microsoft's own.
pub fn for_document(prefix: &Path, document: &Path) -> Result<Bundle> {
    let extension = document.extension().map(|e| e.to_string_lossy().to_ascii_lowercase()).unwrap_or_default();
    let mut candidates: Vec<Bundle> =
        installed(prefix).into_iter().filter(|bundle| !bundle.is_runtime() && bundle.extensions.contains(&extension)).collect();
    // Office applications declare each other's formats for import; the format's owner wins.
    let owner = match extension.as_str() {
        "doc" | "docx" | "docm" | "dot" | "dotx" | "dotm" | "rtf" => Some("com.microsoft.Word"),
        "xls" | "xlsx" | "xlsm" | "xlsb" | "xlt" | "xltx" | "xltm" | "csv" => Some("com.microsoft.Excel"),
        "ppt" | "pptx" | "pptm" | "pot" | "potx" | "potm" | "pps" | "ppsx" => Some("com.microsoft.Powerpoint"),
        _ => None,
    };
    if let Some(position) = owner.and_then(|id| candidates.iter().position(|b| b.identifier.eq_ignore_ascii_case(id))) {
        return Ok(candidates.swap_remove(position));
    }
    match candidates.len() {
        0 => bail!("no installed application opens .{extension} files; pass --app"),
        _ => Ok(candidates.swap_remove(0)),
    }
}
