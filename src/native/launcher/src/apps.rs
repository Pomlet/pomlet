//! Application bundles installed in the prefix's /Applications.

use std::cmp::Ordering;
use std::collections::{BTreeMap, BTreeSet};
use std::fs;
use std::path::{Path, PathBuf};

use anyhow::{bail, Context, Result};
use plist::{Dictionary, Value};

pub struct Bundle {
    /// The Darling path, such as `/Applications/App.app`.
    pub path: String,
    pub identifier: String,
    pub name: String,
    pub executable: String,
    pub version: String,
    pub icon: Option<PathBuf>,
    pub category: Option<String>,
    /// MIME types of the documents the application opens, with the best LSHandlerRank for each.
    pub mime_types: BTreeMap<String, Rank>,
    /// Document extensions with the best LSHandlerRank the application claims for each.
    pub extensions: BTreeMap<String, Rank>,
    /// URL schemes of CFBundleURLTypes, lowercase; never `file`.
    pub url_schemes: BTreeSet<String>,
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
            url_schemes: url_schemes(info),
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

/// A scheme as RFC 3986 defines it: a letter, then letters, digits, "+", "-" and ".".
fn valid_scheme(scheme: &str) -> bool {
    scheme.starts_with(|c: char| c.is_ascii_alphabetic()) && scheme.chars().all(|c| c.is_ascii_alphanumeric() || "+-.".contains(c))
}

fn url_schemes(info: &Dictionary) -> BTreeSet<String> {
    info.get("CFBundleURLTypes")
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .filter_map(Value::as_dictionary)
        .flat_map(|kind| kind.get("CFBundleURLSchemes").and_then(Value::as_array).into_iter().flatten())
        .filter_map(Value::as_string)
        .map(str::to_ascii_lowercase)
        .filter(|scheme| valid_scheme(scheme) && scheme != "file")
        .collect()
}

/// LSHandlerRank, lowest first; types ranked None are never opened by default.
#[derive(Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Debug)]
pub enum Rank {
    Alternate,
    Default,
    Owner,
}

impl Rank {
    /// Launch Services treats a missing rank as Default.
    fn parse(value: Option<&str>) -> Option<Rank> {
        match value {
            Some("Owner") => Some(Rank::Owner),
            Some("Alternate") => Some(Rank::Alternate),
            Some("None") => None,
            _ => Some(Rank::Default),
        }
    }
}

/// The MIME types and extensions of CFBundleDocumentTypes, using the bundle's type declarations
/// first and the shared extension table second.
fn document_types(info: &Dictionary) -> (BTreeMap<String, Rank>, BTreeMap<String, Rank>) {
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

    let mut mime_types = BTreeMap::new();
    let mut extensions = BTreeMap::new();
    for kind in info.get("CFBundleDocumentTypes").and_then(Value::as_array).into_iter().flatten() {
        let Some(kind) = kind.as_dictionary() else { continue };
        let Some(rank) = Rank::parse(kind.get("LSHandlerRank").and_then(Value::as_string)) else { continue };
        let mut kind_types = kind.get("CFBundleTypeMIMETypes").map(strings).unwrap_or_default();
        for content in kind.get("LSItemContentTypes").map(strings).unwrap_or_default() {
            kind_types.extend(declared.iter().filter(|(id, _)| *id == content).map(|(_, mime)| mime.clone()));
        }
        for extension in kind.get("CFBundleTypeExtensions").map(strings).unwrap_or_default() {
            let extension = extension.to_ascii_lowercase();
            if extension == "*" || extension.is_empty() {
                continue;
            }
            kind_types.extend(mime_guess::from_ext(&extension).iter().map(|mime| mime.essence_str().to_owned()));
            let best = extensions.entry(extension).or_insert(rank);
            *best = rank.max(*best);
        }

        for mime in kind_types {
            let best = mime_types.entry(mime).or_insert(rank);
            *best = rank.max(*best);
        }
    }
    mime_types.retain(|mime, _| mime.contains('/') && !mime.contains(';') && mime != "application/octet-stream");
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
        let file = bundle.path.rsplit('/').next().unwrap_or_default();
        bundle.path == query
            || file.eq_ignore_ascii_case(query)
            || file.strip_suffix(".app").is_some_and(|stem| stem.eq_ignore_ascii_case(query))
            || bundle.identifier.eq_ignore_ascii_case(query)
            || bundle.name.eq_ignore_ascii_case(query)
            || bundle.identifier.rsplit('.').next().is_some_and(|last| last.eq_ignore_ascii_case(query))
    };
    installed(prefix)
        .into_iter()
        .find(matches)
        .with_context(|| format!("no installed application matches {query:?}; see `pomlet list`"))
}

/// The application for a URL: the first one that declares its scheme.
pub fn for_scheme(prefix: &Path, scheme: &str) -> Result<Bundle> {
    installed(prefix)
        .into_iter()
        .find(|bundle| !bundle.is_runtime() && bundle.url_schemes.contains(scheme))
        .with_context(|| format!("no installed application opens {scheme}: URLs; pass --app"))
}

/// The application for a document: the one with the highest LSHandlerRank for its extension, as
/// Launch Services picks it; ties go to the first identifier.
pub fn for_document(prefix: &Path, document: &Path) -> Result<Bundle> {
    let extension = document.extension().map(|e| e.to_string_lossy().to_ascii_lowercase()).unwrap_or_default();
    let mut best: Option<(Rank, Bundle)> = None;
    for bundle in installed(prefix).into_iter().filter(|bundle| !bundle.is_runtime()) {
        let Some(&rank) = bundle.extensions.get(&extension) else { continue };
        if best.as_ref().is_none_or(|(current, _)| rank > *current) {
            best = Some((rank, bundle));
        }
    }
    best.map(|(_, bundle)| bundle).with_context(|| format!("no installed application opens .{extension} files; pass --app"))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn kind(rank: Option<&str>, extension: &str) -> Value {
        let mut kind = Dictionary::new();
        kind.insert("CFBundleTypeExtensions".into(), Value::Array(vec![Value::String(extension.into())]));
        if let Some(rank) = rank {
            kind.insert("LSHandlerRank".into(), Value::String(rank.into()));
        }
        Value::Dictionary(kind)
    }

    #[test]
    fn extensions_keep_their_best_rank_and_skip_none() {
        let mut info = Dictionary::new();
        let kinds = vec![kind(Some("Alternate"), "rtf"), kind(Some("Owner"), "RTF"), kind(None, "txt"), kind(Some("None"), "csv")];
        info.insert("CFBundleDocumentTypes".into(), Value::Array(kinds));
        let (mime_types, extensions) = document_types(&info);
        assert_eq!(extensions.get("rtf"), Some(&Rank::Owner));
        assert_eq!(extensions.get("txt"), Some(&Rank::Default));
        assert_eq!(extensions.get("csv"), None);
        assert_eq!(mime_types.get("application/rtf"), Some(&Rank::Owner));
        assert_eq!(mime_types.get("text/plain"), Some(&Rank::Default));
        assert!(!mime_types.contains_key("text/csv"));
    }

    #[test]
    fn url_schemes_are_lowercase_valid_and_never_file() {
        let schemes = ["X-Doc", "file", "1bad", "x-a+b.c"].map(|scheme| Value::String(scheme.into()));
        let mut kind = Dictionary::new();
        kind.insert("CFBundleURLSchemes".into(), Value::Array(schemes.to_vec()));
        let mut info = Dictionary::new();
        info.insert("CFBundleURLTypes".into(), Value::Array(vec![Value::Dictionary(kind)]));
        assert_eq!(url_schemes(&info), BTreeSet::from(["x-doc".to_owned(), "x-a+b.c".to_owned()]));
    }
}
