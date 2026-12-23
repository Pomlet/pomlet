//! Shared MIME-info packages: Pomlet's type for installer packages, and the document types and
//! icons of the installed applications.
//!
//! As on macOS, where the application that declares a type supplies its icon, an application's
//! icon replaces the theme's only for types it exports or that the host does not know. Types the
//! host does not know are defined in `pomlet-<bundle identifier>.xml`, with globs from their
//! extensions. A known type takes an exported type's icon only if the exported type covers all of
//! its globs, so an application exporting a type for `*.xml` leaves every other XML file alone.

use std::collections::{BTreeMap, BTreeSet};
use std::fs::{self, File};
use std::io::{BufReader, BufWriter};
use std::path::{Path, PathBuf};
use std::process::Command;

use anyhow::Result;

use crate::apps::{Bundle, DocumentIcon};
use crate::paths;
use crate::session;

/// The type .pkg installer packages get; double-clicking one opens the package installer.
pub const PACKAGE_TYPE: &str = "application/x-macos-installer-package";
const PACKAGE_FILE: &str = "pomlet.xml";
const PACKAGE_XML: &str = include_str!("../data/mime/packages/pomlet.xml");
const PACKAGE_ICON: &str = "pomlet-package";
const PACKAGE_SVG: &str = include_str!("../data/icons/hicolor/scalable/mimetypes/pomlet-package.svg");
const PACKAGE_PNGS: [(u32, &[u8]); 6] = [
    (16, include_bytes!("../data/icons/hicolor/16x16/mimetypes/pomlet-package.png")),
    (32, include_bytes!("../data/icons/hicolor/32x32/mimetypes/pomlet-package.png")),
    (48, include_bytes!("../data/icons/hicolor/48x48/mimetypes/pomlet-package.png")),
    (64, include_bytes!("../data/icons/hicolor/64x64/mimetypes/pomlet-package.png")),
    (128, include_bytes!("../data/icons/hicolor/128x128/mimetypes/pomlet-package.png")),
    (256, include_bytes!("../data/icons/hicolor/256x256/mimetypes/pomlet-package.png")),
];
/// Application packages are `pomlet-<bundle identifier>.xml`.
const APP_PACKAGE_PREFIX: &str = "pomlet-";
const ICON_SIZES: [u32; 7] = [16, 32, 48, 64, 128, 256, 512];

fn mime_dir() -> PathBuf {
    paths::data().join("mime")
}

fn packages() -> PathBuf {
    mime_dir().join("packages")
}

fn icons() -> PathBuf {
    paths::data().join("icons/hicolor")
}

fn system_data_dirs() -> Vec<PathBuf> {
    let dirs = std::env::var("XDG_DATA_DIRS").ok().filter(|dirs| !dirs.is_empty());
    let dirs = dirs.as_deref().unwrap_or("/usr/local/share:/usr/share");
    dirs.split(':').filter(|dir| Path::new(dir).is_absolute()).map(PathBuf::from).collect()
}

/// The MIME types the host knows, from the compiled databases of the data directories.
#[derive(Default)]
struct Database {
    types: BTreeSet<String>,
    aliases: BTreeMap<String, String>,
    /// Lowercase extensions of `*.ext` globs, with their types.
    extensions: BTreeMap<String, BTreeSet<String>>,
    /// Lowercase globs of each type.
    globs: BTreeMap<String, BTreeSet<String>>,
}

impl Database {
    fn load() -> Database {
        let mut database = Database::default();
        for dir in std::iter::once(paths::data()).chain(system_data_dirs()) {
            database.read(&dir.join("mime"));
        }
        database
    }

    fn read(&mut self, dir: &Path) {
        let read = |name: &str| fs::read_to_string(dir.join(name)).unwrap_or_default();
        self.types.extend(read("types").lines().map(str::to_owned));
        for line in read("aliases").lines() {
            if let Some((alias, mime)) = line.split_once(' ') {
                self.aliases.entry(alias.to_owned()).or_insert_with(|| mime.to_owned());
            }
        }
        // globs2 lines are weight:type:glob, optionally followed by :flags.
        for line in read("globs2").lines().filter(|line| !line.starts_with('#')) {
            let mut fields = line.split(':');
            let (Some(_), Some(mime), Some(glob)) = (fields.next(), fields.next(), fields.next()) else { continue };
            self.globs.entry(mime.to_owned()).or_default().insert(glob.to_lowercase());
            let Some(extension) = glob.strip_prefix("*.") else { continue };
            if extension.contains(['*', '?', '[']) {
                continue;
            }
            self.extensions.entry(extension.to_lowercase()).or_default().insert(mime.to_owned());
        }
    }

    fn canonical(&self, mime: &str) -> Option<String> {
        let mime = mime.to_ascii_lowercase();
        let mime = self.aliases.get(&mime).cloned().unwrap_or(mime);
        self.types.contains(&mime).then_some(mime)
    }

    /// The known types of a document type: its MIME types, else the types of its extensions.
    fn known(&self, document: &DocumentIcon) -> BTreeSet<String> {
        let declared: BTreeSet<String> = document.mime_types.iter().filter_map(|mime| self.canonical(mime)).collect();
        if !declared.is_empty() {
            return declared;
        }

        document.extensions.iter().flat_map(|e| self.extensions.get(e).into_iter().flatten().cloned()).collect()
    }

    /// Whether every glob of a type is one of these extensions.
    fn covered(&self, mime: &str, extensions: &[String]) -> bool {
        let mut globs = self.globs.get(mime).into_iter().flatten();
        globs.all(|glob| glob.strip_prefix("*.").is_some_and(|extension| extensions.iter().any(|e| e == extension)))
    }
}

fn valid_type(mime: &str) -> bool {
    let Some((kind, sub)) = mime.split_once('/') else { return false };
    let token = |part: &str| !part.is_empty() && part.chars().all(|c| c.is_ascii_alphanumeric() || "!#$&-^_.+".contains(c));
    token(kind) && token(sub)
}

/// The name of a type Pomlet defines: its first valid declared MIME type, else one derived from its
/// uniform type identifier or, for legacy entries, its extension.
fn new_type_name(document: &DocumentIcon) -> Option<String> {
    if let Some(mime) = document.mime_types.iter().map(|m| m.to_ascii_lowercase()).find(|m| valid_type(m)) {
        return Some(mime);
    }

    let name = match &document.identifier {
        Some(identifier) => format!("application/x-{}", identifier.to_ascii_lowercase()),
        None => format!("application/x-extension-{}", document.extensions.first()?),
    };
    valid_type(&name).then_some(name)
}

fn escape(text: &str) -> String {
    text.replace('&', "&amp;").replace('<', "&lt;").replace('>', "&gt;").replace('"', "&quot;")
}

/// Hicolor icon names of an application's document types; `_` never occurs in bundle identifiers.
fn icon_name(bundle: &str, mime: &str) -> String {
    format!("{bundle}_{}", mime.replace('/', "-"))
}

/// What Pomlet does for one application's document types.
#[derive(Default, Debug, PartialEq)]
struct Plan {
    /// New types: name, description, extensions.
    defined: Vec<(String, Option<String>, Vec<String>)>,
    /// Icon names by type, for new types and the known types the application exports.
    icons: BTreeMap<String, usize>,
}

fn plan(documents: &[DocumentIcon], database: &Database) -> Plan {
    let mut plan = Plan::default();
    for (index, document) in documents.iter().enumerate() {
        let known = database.known(document);
        if known.is_empty() {
            let Some(name) = new_type_name(document) else { continue };
            if plan.icons.contains_key(&name) || document.extensions.iter().any(|e| !valid_glob(e)) {
                continue;
            }
            plan.defined.push((name.clone(), document.description.clone(), document.extensions.clone()));
            plan.icons.insert(name, index);
        } else if document.exported {
            for mime in known.into_iter().filter(|mime| database.covered(mime, &document.extensions)) {
                plan.icons.entry(mime).or_insert(index);
            }
        }
    }
    plan
}

fn valid_glob(extension: &str) -> bool {
    extension.chars().all(|c| !c.is_control() && !"*?[]/\\<>&\"".contains(c))
}

fn package_xml(plan: &Plan, bundle: &str) -> String {
    let mut xml = String::from(
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<mime-info xmlns=\"http://www.freedesktop.org/standards/shared-mime-info\">\n",
    );
    for mime in plan.icons.keys() {
        xml += &format!("  <mime-type type=\"{}\">\n", escape(mime));
        if let Some((_, description, extensions)) = plan.defined.iter().find(|(name, ..)| name == mime) {
            xml += &format!("    <comment>{}</comment>\n", escape(description.as_deref().unwrap_or(mime)));
            for extension in extensions {
                xml += &format!("    <glob pattern=\"*.{}\"/>\n", escape(extension));
            }
        }
        xml += &format!("    <icon name=\"{}\"/>\n  </mime-type>\n", escape(&icon_name(bundle, mime)));
    }
    xml + "</mime-info>\n"
}

/// Writes PNGs of an .icns file at the sizes it contains into `<size>/<context>/<name>.png`;
/// returns whether any were written.
pub fn write_icns(path: &Path, context: &str, name: &str) -> bool {
    let Ok(family) = File::open(path).and_then(|file| icns::IconFamily::read(BufReader::new(file))) else { return false };
    let available = family.available_icons();
    let mut written = false;
    for size in ICON_SIZES {
        let Some(kind) = available
            .iter()
            .filter(|kind| !kind.is_mask() && kind.pixel_width() == size)
            .min_by_key(|kind| kind.pixel_density())
        else {
            continue;
        };
        let Ok(image) = family.get_icon_with_type(*kind) else { continue };
        let target = icons().join(format!("{size}x{size}/{context}/{name}.png"));
        let result = fs::create_dir_all(target.parent().unwrap())
            .and_then(|()| File::create(&target))
            .and_then(|file| image.write_png(BufWriter::new(file)));
        written |= result.is_ok();
    }
    written
}

/// Removes the icons in `<size>/<context>/` whose names start with `prefix`.
pub fn remove_icons(context: &str, prefix: &str) {
    for size in fs::read_dir(icons()).into_iter().flatten().flatten() {
        for icon in fs::read_dir(size.path().join(context)).into_iter().flatten().flatten() {
            if icon.file_name().to_string_lossy().starts_with(prefix) {
                let _ = fs::remove_file(icon.path());
            }
        }
    }
}

/// Whether a distribution package installed Pomlet's MIME package in a system data directory.
fn packaged() -> bool {
    system_data_dirs().iter().any(|dir| dir.join("mime/packages").join(PACKAGE_FILE).is_file())
}

fn write_package_type() -> Result<()> {
    fs::create_dir_all(packages())?;
    fs::write(packages().join(PACKAGE_FILE), PACKAGE_XML)?;
    let scalable = icons().join("scalable/mimetypes");
    fs::create_dir_all(&scalable)?;
    fs::write(scalable.join(format!("{PACKAGE_ICON}.svg")), PACKAGE_SVG)?;
    for (size, png) in PACKAGE_PNGS {
        let dir = icons().join(format!("{size}x{size}/mimetypes"));
        fs::create_dir_all(&dir)?;
        fs::write(dir.join(format!("{PACKAGE_ICON}.png")), png)?;
    }
    Ok(())
}

fn remove_package_type() {
    let _ = fs::remove_file(packages().join(PACKAGE_FILE));
    let _ = fs::remove_file(icons().join(format!("scalable/mimetypes/{PACKAGE_ICON}.svg")));
    remove_icons("mimetypes", &format!("{PACKAGE_ICON}.png"));
}

fn app_package(identifier: &str) -> PathBuf {
    packages().join(format!("{APP_PACKAGE_PREFIX}{identifier}.xml"))
}

fn remove_app(identifier: &str) {
    let _ = fs::remove_file(app_package(identifier));
    remove_icons("mimetypes", &format!("{identifier}_"));
}

/// The bundle identifiers of the application packages in the user's MIME directory.
fn app_packages() -> Vec<String> {
    let mut found = Vec::new();
    for entry in fs::read_dir(packages()).into_iter().flatten().flatten() {
        let name = entry.file_name().to_string_lossy().into_owned();
        if let Some(identifier) = name.strip_prefix(APP_PACKAGE_PREFIX).and_then(|rest| rest.strip_suffix(".xml")) {
            found.push(identifier.to_owned());
        }
    }
    found
}

fn update_database() {
    if session::command_exists("update-mime-database") && mime_dir().is_dir() {
        let _ = session::quiet(Command::new("update-mime-database").arg(mime_dir())).status();
    }
}

/// Writes Pomlet's package type and the applications' document types and icons, removes those of
/// applications no longer installed, and returns the types each application gets associated with:
/// the new types of the documents it opens.
pub fn sync(bundles: &[&Bundle]) -> Result<BTreeMap<String, Vec<String>>> {
    if packaged() {
        remove_package_type();
    } else {
        write_package_type()?;
    }
    // The host's types are read without the applications' packages, so a type stays defined only
    // while an application needs it.
    let previous = app_packages();
    for identifier in &previous {
        remove_app(identifier);
    }
    if !previous.is_empty() {
        update_database();
    }
    let database = Database::load();
    let mut associations = BTreeMap::new();
    for bundle in bundles {
        let mut plan = plan(&bundle.document_icons, &database);
        plan.icons.retain(|mime, index| write_icns(&bundle.document_icons[*index].icon, "mimetypes", &icon_name(&bundle.identifier, mime)));
        plan.defined.retain(|(name, ..)| plan.icons.contains_key(name));
        if plan.icons.is_empty() {
            continue;
        }

        fs::create_dir_all(packages())?;
        fs::write(app_package(&bundle.identifier), package_xml(&plan, &bundle.identifier))?;
        let opened = plan
            .defined
            .iter()
            .filter(|(name, ..)| bundle.document_icons[plan.icons[name]].rank.is_some())
            .map(|(name, ..)| name.clone())
            .collect();
        associations.insert(bundle.identifier.clone(), opened);
    }
    update_database();
    Ok(associations)
}

/// Whether Pomlet's package type or an application's types are installed for this user.
pub fn installed() -> bool {
    packages().join(PACKAGE_FILE).is_file() || !app_packages().is_empty()
}

pub fn remove() {
    remove_package_type();
    for identifier in app_packages() {
        remove_app(&identifier);
    }
    update_database();
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::apps::Rank;

    fn document(identifier: Option<&str>, mime: Option<&str>, extension: &str, exported: bool) -> DocumentIcon {
        DocumentIcon {
            identifier: identifier.map(str::to_owned),
            description: Some("Example & <document>".to_owned()),
            mime_types: mime.into_iter().map(str::to_owned).collect(),
            extensions: vec![extension.to_owned()],
            icon: PathBuf::from("Document.icns"),
            exported,
            rank: Some(Rank::Default),
        }
    }

    fn database() -> Database {
        let mut database = Database::default();
        database.types.extend(["text/plain".to_owned(), "application/vnd.oasis.opendocument.text".to_owned()]);
        database.aliases.insert("text/x-plain".to_owned(), "text/plain".to_owned());
        database.extensions.insert("txt".to_owned(), BTreeSet::from(["text/plain".to_owned()]));
        database.extensions.insert("odt".to_owned(), BTreeSet::from(["application/vnd.oasis.opendocument.text".to_owned()]));
        database.globs.insert("text/plain".to_owned(), BTreeSet::from(["*.txt".to_owned()]));
        database.globs.insert("application/vnd.oasis.opendocument.text".to_owned(), BTreeSet::from(["*.odt".to_owned()]));
        database.types.insert("application/xml".to_owned());
        database.extensions.insert("xml".to_owned(), BTreeSet::from(["application/xml".to_owned()]));
        database.globs.insert("application/xml".to_owned(), BTreeSet::from(["*.xml".to_owned(), "*.xsd".to_owned()]));
        database
    }

    #[test]
    fn unknown_types_are_defined_and_known_ones_keep_the_theme_icon_unless_exported_whole() {
        let documents = [
            document(Some("com.example.note"), None, "note", true),
            document(Some("com.example.text"), Some("text/x-plain"), "txt", true),
            document(Some("org.oasis.text"), None, "odt", false),
            document(None, None, "old", false),
            document(Some("com.example.data"), Some("Application/X-Example-Data"), "exd", false),
            document(Some("com.example.bad"), None, "a*b", true),
            document(Some("com.example.markup"), None, "xml", true),
        ];
        let plan = plan(&documents, &database());
        let defined: Vec<_> = plan.defined.iter().map(|(name, _, extensions)| (name.as_str(), extensions.join(","))).collect();
        assert_eq!(
            defined,
            [
                ("application/x-com.example.note", "note".to_owned()),
                ("application/x-extension-old", "old".to_owned()),
                ("application/x-example-data", "exd".to_owned()),
            ]
        );
        let icons: Vec<_> = plan.icons.iter().map(|(mime, index)| (mime.as_str(), *index)).collect();
        assert_eq!(
            icons,
            [
                ("application/x-com.example.note", 0),
                ("application/x-example-data", 4),
                ("application/x-extension-old", 3),
                ("text/plain", 1),
            ]
        );
    }

    #[test]
    fn packages_define_new_types_and_only_set_icons_of_known_ones() {
        let documents = [document(Some("com.example.note"), None, "note", true), document(None, Some("text/plain"), "txt", true)];
        let xml = package_xml(&plan(&documents, &database()), "com.example.App");
        assert_eq!(
            xml,
            "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<mime-info xmlns=\"http://www.freedesktop.org/standards/shared-mime-info\">\n\
             \x20 <mime-type type=\"application/x-com.example.note\">\n\
             \x20   <comment>Example &amp; &lt;document&gt;</comment>\n\
             \x20   <glob pattern=\"*.note\"/>\n\
             \x20   <icon name=\"com.example.App_application-x-com.example.note\"/>\n\
             \x20 </mime-type>\n\
             \x20 <mime-type type=\"text/plain\">\n\
             \x20   <icon name=\"com.example.App_text-plain\"/>\n\
             \x20 </mime-type>\n\
             </mime-info>\n"
        );
    }
}
