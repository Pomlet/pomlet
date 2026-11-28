//! Website data stores: one WebKit network session per store identity.

use std::cell::RefCell;
use std::collections::HashMap;
use std::fs::DirBuilder;
use std::os::unix::fs::DirBuilderExt;
use std::path::{Path, PathBuf};
use std::rc::{Rc, Weak};
use std::time::{SystemTime, UNIX_EPOCH};

use webkit6::{CookiePersistentStorage, NetworkSession, WebsiteDataTypes};

use crate::protocol::{ClearOutcome, DataMask, StoreId};

pub struct Store {
    pub session: NetworkSession,
    persistent: bool,
    created_us: u64,
}

#[derive(Debug, thiserror::Error)]
pub enum StoreError {
    #[error("persistent stores need a data directory")]
    NoDataDirectory,
    #[error("store directory could not be created")]
    Directory(#[from] std::io::Error),
}

/// Ephemeral stores live while a view or lease holds them; persistent stores
/// stay open so that one directory never backs two sessions.
pub struct Stores {
    data_directory: Option<PathBuf>,
    ephemeral: RefCell<HashMap<u64, Weak<Store>>>,
    persistent: RefCell<HashMap<u64, Rc<Store>>>,
}

impl Stores {
    pub fn new(data_directory: Option<PathBuf>) -> Self {
        Stores { data_directory, ephemeral: Default::default(), persistent: Default::default() }
    }

    pub fn lease(&self, key: StoreId) -> Result<Rc<Store>, StoreError> {
        if key.persistent {
            if let Some(store) = self.persistent.borrow().get(&key.id) {
                return Ok(store.clone());
            }
            let root = self.data_directory.as_deref().ok_or(StoreError::NoDataDirectory)?;
            let store = Rc::new(Store::persistent(&store_directory(root, key.id))?);
            self.persistent.borrow_mut().insert(key.id, store.clone());
            return Ok(store);
        }

        let mut ephemeral = self.ephemeral.borrow_mut();
        if let Some(store) = ephemeral.get(&key.id).and_then(Weak::upgrade) {
            return Ok(store);
        }
        ephemeral.retain(|_, store| store.strong_count() > 0);
        let store = Rc::new(Store::new(NetworkSession::new_ephemeral(), false));
        ephemeral.insert(key.id, Rc::downgrade(&store));
        Ok(store)
    }
}

fn store_directory(root: &Path, id: u64) -> PathBuf {
    if id == 0 { root.to_owned() } else { root.join("stores").join(format!("{id:016x}")) }
}

fn now_us() -> u64 {
    SystemTime::now().duration_since(UNIX_EPOCH).map_or(0, |elapsed| elapsed.as_micros() as u64)
}

impl Store {
    fn new(session: NetworkSession, persistent: bool) -> Self {
        Store { session, persistent, created_us: now_us() }
    }

    fn persistent(directory: &Path) -> Result<Self, StoreError> {
        let (data, cache) = (directory.join("data"), directory.join("cache"));
        let mut builder = DirBuilder::new();
        builder.recursive(true).mode(0o700);
        builder.create(&data)?;
        builder.create(&cache)?;

        let session = NetworkSession::new(data.to_str(), cache.to_str());
        if let Some(cookies) = session.cookie_manager() {
            let database = data.join("cookies.sqlite3");
            cookies.set_persistent_storage(&database.to_string_lossy(), CookiePersistentStorage::Sqlite);
        }
        Ok(Store::new(session, true))
    }

    /// Removes data modified since `since_us` (Unix microseconds, 0 = always).
    pub async fn clear(&self, mask: DataMask, since_us: u64, cancellable: &gio::Cancellable) -> ClearOutcome {
        let now = now_us();
        if since_us > now {
            return ClearOutcome::Done;
        }
        // A new ephemeral store holds nothing older than itself.
        let all_dates = since_us == 0 || (!self.persistent && since_us <= self.created_us);
        // GTK cannot remove cookies by modification time.
        if !all_dates && mask.contains(DataMask::COOKIES) {
            return ClearOutcome::UnsupportedRange;
        }

        let types = website_data_types(mask);
        if types.is_empty() {
            return ClearOutcome::Done;
        }
        let Some(manager) = self.session.website_data_manager() else { return ClearOutcome::Failed };
        let timespan = if all_dates { 0 } else { (now - since_us) as i64 };
        let (sender, receiver) = futures_channel::oneshot::channel();
        manager.clear(types, glib::TimeSpan(timespan), Some(cancellable), move |result| {
            let _ = sender.send(result.is_ok());
        });
        match receiver.await {
            Ok(true) => ClearOutcome::Done,
            _ => ClearOutcome::Failed,
        }
    }
}

fn website_data_types(mask: DataMask) -> WebsiteDataTypes {
    // WebSQL has no storage in this engine.
    let mapping = [
        (DataMask::MEMORY_CACHE, WebsiteDataTypes::MEMORY_CACHE),
        (DataMask::DISK_CACHE, WebsiteDataTypes::DISK_CACHE),
        (DataMask::OFFLINE_CACHE, WebsiteDataTypes::OFFLINE_APPLICATION_CACHE),
        (DataMask::COOKIES, WebsiteDataTypes::COOKIES),
        (DataMask::SESSION_STORAGE, WebsiteDataTypes::SESSION_STORAGE),
        (DataMask::LOCAL_STORAGE, WebsiteDataTypes::LOCAL_STORAGE),
        (DataMask::INDEXED_DB, WebsiteDataTypes::INDEXEDDB_DATABASES),
        (DataMask::FETCH_CACHE, WebsiteDataTypes::DOM_CACHE),
        (DataMask::SERVICE_WORKERS, WebsiteDataTypes::SERVICE_WORKER_REGISTRATIONS),
    ];
    mapping
        .into_iter()
        .filter(|(bit, _)| mask.contains(*bit))
        .fold(WebsiteDataTypes::empty(), |types, (_, kind)| types | kind)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn maps_every_stored_category() {
        assert_eq!(website_data_types(DataMask::WEBSQL), WebsiteDataTypes::empty());
        let all = website_data_types(DataMask::all());
        assert!(all.contains(WebsiteDataTypes::COOKIES | WebsiteDataTypes::DOM_CACHE));
        assert_eq!(all.bits().count_ones(), 9);
    }

    #[test]
    fn default_persistent_store_uses_the_data_root() {
        assert_eq!(store_directory(Path::new("/d"), 0), Path::new("/d"));
        assert_eq!(store_directory(Path::new("/d"), 255), Path::new("/d/stores/00000000000000ff"));
    }
}
