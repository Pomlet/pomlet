// The host half of Darling's AppleKeyStore. secd's libaks asks this helper to wrap
// and unwrap item keys; the key-encryption keys are derived from one secret per keybag, kept in the
// Linux Secret Service or, where none answers, in a file only the user can read. They never reach
// the Darling side. The protocol crate describes the socket frames.

mod secret;

use std::fs;
use std::io::{self, Read, Write};
use std::os::fd::AsRawFd;
use std::os::unix::fs::{DirBuilderExt, OpenOptionsExt, PermissionsExt};
use std::os::unix::net::{UnixListener, UnixStream};
use std::path::{Path, PathBuf};
use std::process::ExitCode;
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

use aes_kw::{KeyInit, KwAes256};
use hkdf::Hkdf;
use sha2::Sha256;
use pomlet_keystore_protocol::{
    MAX_PAYLOAD, OP_STATE, OP_UNWRAP, OP_UUID, OP_WRAP, STATUS_BAD_ARGUMENT, STATUS_DECODE, STATUS_LOCKED, STATUS_OK,
};
use zeroize::Zeroizing;

const SECRET_LEN: usize = 32;

type Secret = Zeroizing<[u8; SECRET_LEN]>;

// Retrying a failed lookup at once would ask to unlock the keyring again for each of secd's requests.
const RETRY: Duration = Duration::from_secs(30);

#[derive(Default)]
struct Cache {
    secret: Option<Secret>,
    failed: Option<Instant>,
}

#[derive(Clone, Copy, PartialEq, Debug)]
enum Backend {
    SecretService,
    File,
}

struct Keybag {
    id: String,
    state: PathBuf,
}

impl Keybag {
    fn key_file(&self) -> PathBuf {
        self.state.join(format!("{}.key", self.id))
    }

    // Present once the secret lives in the Secret Service, so a later failure to reach it reads as
    // locked instead of creating a second secret that would orphan every item.
    fn marker(&self) -> PathBuf {
        self.state.join(format!("{}.secret-service", self.id))
    }

    fn backend(&self) -> Option<Backend> {
        if self.key_file().exists() {
            Some(Backend::File)
        } else if self.marker().exists() {
            Some(Backend::SecretService)
        } else {
            None
        }
    }

    fn prepare_state(&self) -> io::Result<()> {
        fs::DirBuilder::new().recursive(true).mode(0o700).create(&self.state)?;
        fs::set_permissions(&self.state, fs::Permissions::from_mode(0o700))
    }

    // The keybag's secret, created on first use. None while it cannot be had (a locked or absent
    // Secret Service that already holds it, or a dismissed unlock prompt).
    fn load(&self) -> Option<Secret> {
        match self.backend() {
            Some(Backend::File) => read_key_file(&self.key_file()),
            Some(Backend::SecretService) => secret::lookup(&self.id).ok().flatten().and_then(|hex| decode_hex(&hex)),
            None => self.create(),
        }
    }

    fn create(&self) -> Option<Secret> {
        self.prepare_state().ok()?;
        match secret::lookup(&self.id) {
            Ok(Some(hex)) => {
                let secret = decode_hex(&hex)?;
                fs::File::create(self.marker()).ok()?;
                return Some(secret);
            }
            Ok(None) => {
                let secret = random_secret()?;
                if secret::store(&self.id, &encode_hex(&secret[..])).is_ok() {
                    fs::File::create(self.marker()).ok()?;
                    return Some(secret);
                }
            }
            Err(_) => {}
        }
        eprintln!("pomlet-keystore: no Secret Service; keeping the keychain key in {}", self.state.display());
        let secret = random_secret()?;
        let mut file = fs::OpenOptions::new().write(true).create_new(true).mode(0o600).open(self.key_file()).ok()?;
        file.write_all(encode_hex(&secret[..]).as_bytes()).ok()?;
        file.sync_all().ok()?;
        Some(secret)
    }

    fn forget(&self) -> io::Result<()> {
        if self.backend() != Some(Backend::File) {
            secret::clear(&self.id).map_err(io::Error::other)?;
        }
        for path in [self.key_file(), self.marker()] {
            match fs::remove_file(path) {
                Err(error) if error.kind() != io::ErrorKind::NotFound => return Err(error),
                _ => {}
            }
        }
        Ok(())
    }
}

fn read_key_file(path: &Path) -> Option<Secret> {
    let text = Zeroizing::new(fs::read_to_string(path).ok()?);
    decode_hex(text.trim())
}

fn random_secret() -> Option<Secret> {
    let mut secret = Zeroizing::new([0u8; SECRET_LEN]);
    getrandom::fill(&mut secret[..]).ok()?;
    Some(secret)
}

fn encode_hex(bytes: &[u8]) -> Zeroizing<String> {
    let mut text = Zeroizing::new(String::with_capacity(bytes.len() * 2));
    for byte in bytes {
        text.push(char::from_digit(u32::from(byte >> 4), 16).unwrap());
        text.push(char::from_digit(u32::from(byte & 15), 16).unwrap());
    }
    text
}

fn decode_hex(text: &str) -> Option<Secret> {
    let digits = text.as_bytes();
    if digits.len() != SECRET_LEN * 2 {
        return None;
    }
    let mut secret = Zeroizing::new([0u8; SECRET_LEN]);
    for (byte, pair) in secret.iter_mut().zip(digits.chunks(2)) {
        let high = char::from(pair[0]).to_digit(16)?;
        let low = char::from(pair[1]).to_digit(16)?;
        *byte = (high << 4 | low) as u8;
    }
    Some(secret)
}

fn derive<const N: usize>(secret: &Secret, info: &[u8]) -> Zeroizing<[u8; N]> {
    let mut output = Zeroizing::new([0u8; N]);
    Hkdf::<Sha256>::new(None, &secret[..]).expand(info, &mut output[..]).expect("HKDF output fits");
    output
}

// Each key class has its own key-encryption key, so a key wrapped for one class does not unwrap
// as another. The derivation labels keep the project's former name: other labels would derive
// other keys and lose every wrapped key.
fn class_kek(secret: &Secret, class: u32) -> KwAes256 {
    let mut info = b"org.darlinghq.Oriel.Keybag class ".to_vec();
    info.extend_from_slice(&class.to_be_bytes());
    let key = derive::<32>(secret, &info);
    KwAes256::new_from_slice(&key[..]).expect("AES-256 key length")
}

fn wrap_item_key(kek: &KwAes256, key: &[u8]) -> Result<Vec<u8>, aes_kw::Error> {
    let mut wrapped = vec![0; key.len() + 8];
    kek.wrap_key(key, &mut wrapped)?;
    Ok(wrapped)
}

// The buffer is zeroized when the integrity check fails, as it then holds unchecked plaintext.
fn unwrap_item_key(kek: &KwAes256, wrapped: &[u8]) -> Result<Vec<u8>, aes_kw::Error> {
    let mut key = Zeroizing::new(vec![0; wrapped.len()]);
    let len = kek.unwrap_key(wrapped, &mut key)?.len();
    key.truncate(len);
    Ok(std::mem::take(&mut *key))
}

fn bag_uuid(secret: &Secret) -> [u8; 16] {
    let mut uuid = *derive::<16>(secret, b"org.darlinghq.Oriel.Keybag uuid");
    uuid[6] = uuid[6] & 0x0f | 0x40;
    uuid[8] = uuid[8] & 0x3f | 0x80;
    uuid
}

// The answer to one request: a status and its payload.
fn answer(keybag: &Keybag, cache: &Mutex<Cache>, op: u32, class: u32, payload: &[u8]) -> (u32, Vec<u8>) {
    let mut cache = cache.lock().unwrap_or_else(|poison| poison.into_inner());
    if cache.secret.is_none() && cache.failed.is_none_or(|at| at.elapsed() >= RETRY) {
        cache.secret = keybag.load();
        cache.failed = cache.secret.is_none().then(Instant::now);
    }
    let Some(secret) = cache.secret.as_ref() else {
        return (STATUS_LOCKED, Vec::new());
    };

    match op {
        OP_STATE => (STATUS_OK, Vec::new()),
        OP_UUID => (STATUS_OK, bag_uuid(secret).to_vec()),
        // RFC 3394 takes at least two 64-bit blocks
        OP_WRAP if payload.len() < 16 || payload.len() % 8 != 0 => (STATUS_BAD_ARGUMENT, Vec::new()),
        OP_WRAP => match wrap_item_key(&class_kek(secret, class), payload) {
            Ok(wrapped) => (STATUS_OK, wrapped),
            Err(_) => (STATUS_BAD_ARGUMENT, Vec::new()),
        },
        OP_UNWRAP if payload.len() < 24 => (STATUS_DECODE, Vec::new()),
        OP_UNWRAP => match unwrap_item_key(&class_kek(secret, class), payload) {
            Ok(key) => (STATUS_OK, key),
            Err(_) => (STATUS_DECODE, Vec::new()),
        },
        _ => (STATUS_BAD_ARGUMENT, Vec::new()),
    }
}

fn peer_uid(stream: &UnixStream) -> Option<u32> {
    let mut credentials = libc::ucred { pid: 0, uid: 0, gid: 0 };
    let mut length = std::mem::size_of::<libc::ucred>() as libc::socklen_t;
    // SAFETY: SO_PEERCRED fills a ucred of the given length.
    let result = unsafe {
        libc::getsockopt(stream.as_raw_fd(), libc::SOL_SOCKET, libc::SO_PEERCRED,
                         (&mut credentials as *mut libc::ucred).cast(), &mut length)
    };
    (result == 0).then_some(credentials.uid)
}

fn read_u32s<const N: usize>(stream: &mut UnixStream) -> io::Result<[u32; N]> {
    let mut words = [0u32; N];
    for word in &mut words {
        let mut bytes = [0u8; 4];
        stream.read_exact(&mut bytes)?;
        *word = u32::from_be_bytes(bytes);
    }
    Ok(words)
}

fn serve(mut stream: UnixStream, keybag: &Keybag, cache: &Mutex<Cache>) -> io::Result<()> {
    stream.set_read_timeout(Some(Duration::from_secs(10)))?;
    let [length, op, class] = read_u32s::<3>(&mut stream)?;
    let length = length as usize;
    if length > MAX_PAYLOAD {
        return Err(io::ErrorKind::InvalidData.into());
    }
    let mut payload = Zeroizing::new(vec![0u8; length]);
    stream.read_exact(&mut payload)?;

    let (status, reply) = answer(keybag, cache, op, class, &payload);
    let reply = Zeroizing::new(reply);
    let mut frame = Zeroizing::new(Vec::with_capacity(8 + reply.len()));
    frame.extend_from_slice(&(reply.len() as u32).to_be_bytes());
    frame.extend_from_slice(&status.to_be_bytes());
    frame.extend_from_slice(&reply);
    stream.write_all(&frame)
}

fn listen(socket: &Path) -> io::Result<UnixListener> {
    // Binding relative to the socket's directory avoids the sockaddr_un length limit.
    let directory = socket.parent().filter(|parent| !parent.as_os_str().is_empty()).unwrap_or(Path::new("."));
    std::env::set_current_dir(directory)?;
    let name = socket.file_name().ok_or_else(|| io::Error::from(io::ErrorKind::InvalidInput))?;
    match UnixListener::bind(name) {
        Err(error) if error.kind() == io::ErrorKind::AddrInUse => {
            if UnixStream::connect(name).is_ok() {
                return Err(error);
            }
            fs::remove_file(name)?;
            UnixListener::bind(name)
        }
        result => result,
    }
}

fn run(socket: &Path, keybag: Keybag) -> io::Result<()> {
    let listener = listen(socket)?;
    println!("POMLET_KEYSTORE_READY");
    io::stdout().flush()?;

    let keybag = Arc::new(keybag);
    let cache = Arc::new(Mutex::new(Cache::default()));
    for stream in listener.incoming() {
        let Ok(stream) = stream else { continue };
        // SAFETY: getuid cannot fail.
        let uid = peer_uid(&stream);
        if uid != Some(unsafe { libc::getuid() }) {
            eprintln!("pomlet-keystore: refused a connection from uid {uid:?}");
            continue;
        }

        let (keybag, cache) = (keybag.clone(), cache.clone());
        std::thread::spawn(move || {
            if let Err(error) = serve(stream, &keybag, &cache) {
                eprintln!("pomlet-keystore: dropped a request: {error}");
            }
        });
    }
    Ok(())
}

const USAGE: &str = "usage: pomlet-keystore --keybag ID --state-directory DIR (--socket PATH | --backend | --forget)";

fn main() -> ExitCode {
    let mut arguments = std::env::args().skip(1);
    let (mut id, mut state, mut socket, mut action) = (None, None, None, None);
    while let Some(argument) = arguments.next() {
        match argument.as_str() {
            "--keybag" => id = arguments.next(),
            "--state-directory" => state = arguments.next().map(PathBuf::from),
            "--socket" => {
                socket = arguments.next().map(PathBuf::from);
                action = Some("serve");
            }
            "--backend" => action = Some("backend"),
            "--forget" => action = Some("forget"),
            _ => {
                eprintln!("{USAGE}");
                return ExitCode::from(2);
            }
        }
    }
    let valid = |id: &String| !id.is_empty() && id.bytes().all(|b| b.is_ascii_alphanumeric() || b"._-".contains(&b));
    let (Some(id), Some(state), Some(action)) = (id.filter(valid), state, action) else {
        eprintln!("{USAGE}");
        return ExitCode::from(2);
    };
    let keybag = Keybag { id, state };

    let result = match action {
        "serve" => run(socket.as_deref().unwrap_or(Path::new("")), keybag),
        "backend" => {
            println!("{}", match keybag.backend() {
                Some(Backend::SecretService) => "secret-service",
                Some(Backend::File) => "file",
                None => "none",
            });
            Ok(())
        }
        _ => keybag.forget(),
    };
    match result {
        Ok(()) => ExitCode::SUCCESS,
        Err(error) => {
            eprintln!("pomlet-keystore: {error}");
            ExitCode::FAILURE
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn secret(byte: u8) -> Secret {
        Zeroizing::new([byte; SECRET_LEN])
    }

    fn scratch(name: &str) -> Keybag {
        let state = std::env::temp_dir().join(format!("pomlet-keystore-test-{}-{name}", std::process::id()));
        Keybag { id: "test".into(), state }
    }

    #[test]
    fn wraps_per_class() {
        let key = [7u8; 32];
        let wrapped = wrap_item_key(&class_kek(&secret(1), 3), &key).unwrap();
        assert_eq!(wrapped.len(), key.len() + 8);
        assert_eq!(unwrap_item_key(&class_kek(&secret(1), 3), &wrapped).unwrap(), key);
        assert!(unwrap_item_key(&class_kek(&secret(1), 4), &wrapped).is_err());
        assert!(unwrap_item_key(&class_kek(&secret(2), 3), &wrapped).is_err());
    }

    #[test]
    fn hex_round_trips() {
        let original = secret(0xa5);
        assert_eq!(*decode_hex(&encode_hex(&original[..])).unwrap(), *original);
        assert!(decode_hex("00").is_none());
    }

    #[test]
    fn uuid_is_stable_version_4() {
        let uuid = bag_uuid(&secret(9));
        assert_eq!(uuid, bag_uuid(&secret(9)));
        assert_ne!(uuid, bag_uuid(&secret(8)));
        assert_eq!(uuid[6] >> 4, 4);
        assert_eq!(uuid[8] >> 6, 2);
    }

    #[test]
    fn file_backend_keeps_its_secret() {
        let keybag = scratch("file");
        keybag.prepare_state().unwrap();
        fs::write(keybag.key_file(), encode_hex(&secret(3)[..]).as_bytes()).unwrap();
        assert_eq!(keybag.backend(), Some(Backend::File));
        assert_eq!(*keybag.load().unwrap(), *secret(3));
        keybag.forget().unwrap();
        assert_eq!(keybag.backend(), None);
        fs::remove_dir_all(&keybag.state).unwrap();
    }

    #[test]
    fn answers_requests() {
        let keybag = scratch("answers");
        let cache = Mutex::new(Cache { secret: Some(secret(5)), failed: None });
        assert_eq!(answer(&keybag, &cache, OP_WRAP, 1, &[0; 12]).0, STATUS_BAD_ARGUMENT);
        assert_eq!(answer(&keybag, &cache, OP_UNWRAP, 1, &[0; 40]).0, STATUS_DECODE);
        assert_eq!(answer(&keybag, &cache, OP_UNWRAP, 1, &[0; 3]).0, STATUS_DECODE);
        let (status, wrapped) = answer(&keybag, &cache, OP_WRAP, 1, &[1; 32]);
        assert_eq!(status, STATUS_OK);
        assert_eq!(answer(&keybag, &cache, OP_UNWRAP, 1, &wrapped), (STATUS_OK, vec![1; 32]));
        assert_eq!(answer(&keybag, &cache, OP_UNWRAP, 2, &wrapped).0, STATUS_DECODE);
        assert_eq!(answer(&keybag, &cache, 99, 1, &[]).0, STATUS_BAD_ARGUMENT);
        assert!(!keybag.state.exists());
    }

    #[test]
    fn locked_while_the_secret_is_unavailable() {
        let keybag = scratch("locked");
        keybag.prepare_state().unwrap();
        fs::File::create(keybag.key_file()).unwrap();
        let cache = Mutex::new(Cache::default());
        assert_eq!(answer(&keybag, &cache, OP_STATE, 0, &[]).0, STATUS_LOCKED);
        fs::write(keybag.key_file(), encode_hex(&secret(4)[..]).as_bytes()).unwrap();
        assert_eq!(answer(&keybag, &cache, OP_WRAP, 1, &[1; 32]).0, STATUS_LOCKED);
        cache.lock().unwrap().failed = Some(Instant::now() - RETRY);
        assert_eq!(answer(&keybag, &cache, OP_WRAP, 1, &[1; 32]).0, STATUS_OK);
        fs::remove_dir_all(&keybag.state).unwrap();
    }
}
