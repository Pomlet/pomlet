//! Helpers that sessions share, such as the web view engine of a prefix and display.
//!
//! The first session starts them and records them in their directory; any number of later sessions
//! attach to them. Each session holds a shared lock on `users.lock` while it runs, and the session that
//! ends last stops them. `shared.lock` serializes starting, attaching and stopping.

use std::collections::BTreeMap;
use std::fs::{self, File, OpenOptions};
use std::os::fd::AsRawFd;
use std::os::unix::fs::OpenOptionsExt;
use std::path::{Path, PathBuf};
use std::thread::sleep;
use std::time::{Duration, Instant};

use anyhow::{Context, Result};
use rustix::fs::{flock, FlockOperation};
use serde::{Deserialize, Serialize};

const RECORD: &str = "shared.json";

#[derive(Clone, Copy, Serialize, Deserialize, PartialEq, Debug)]
pub struct Process {
    pub pid: i32,
    /// The start time from /proc, so a reused PID is not mistaken for the helper.
    pub started: u64,
}

impl Process {
    /// None if the process has exited.
    pub fn new(pid: u32) -> Option<Process> {
        let pid = pid as i32;
        Some(Process { pid, started: start_time(pid)? })
    }

    pub fn alive(&self) -> bool {
        start_time(self.pid) == Some(self.started)
    }
}

/// The start time of a process that has not exited; zombies count as exited.
fn start_time(pid: i32) -> Option<u64> {
    // comm may contain spaces and parentheses, so fields count from its closing one.
    let stat = fs::read_to_string(format!("/proc/{pid}/stat")).ok()?;
    let mut fields = stat.rsplit_once(')')?.1.split_whitespace();
    if fields.next()? == "Z" {
        return None;
    }
    fields.nth(18)?.parse().ok()
}

#[derive(Default, Serialize, Deserialize, Debug)]
pub struct Record {
    pub processes: Vec<Process>,
    /// The helpers' files and sockets in the directory, which go with them.
    pub files: Vec<String>,
    /// Variables that tell applications where the helpers are.
    pub environment: BTreeMap<String, String>,
}

impl Record {
    /// Whether all helpers run and all their files exist in DIRECTORY.
    pub fn alive(&self, directory: &Path) -> bool {
        self.processes.iter().all(Process::alive) && self.files.iter().all(|file| directory.join(file).exists())
    }

    /// Terminates the helpers' process groups, then removes their files from DIRECTORY.
    fn stop(&self, directory: &Path) {
        let signal = |signal| {
            for process in self.processes.iter().filter(|process| process.alive()) {
                // SAFETY: kill(2) takes no pointers; each helper leads its own process group.
                unsafe { libc::kill(-process.pid, signal) };
            }
        };
        signal(libc::SIGTERM);
        let deadline = Instant::now() + Duration::from_secs(6);
        while self.processes.iter().any(Process::alive) && Instant::now() < deadline {
            sleep(Duration::from_millis(50));
        }
        signal(libc::SIGKILL);
        for file in &self.files {
            let _ = fs::remove_file(directory.join(file));
        }
    }
}

fn lock_file(path: &Path) -> Result<File> {
    OpenOptions::new()
        .read(true)
        .write(true)
        .create(true)
        .mode(0o600)
        .custom_flags(libc::O_NOFOLLOW | libc::O_CLOEXEC)
        .open(path)
        .with_context(|| format!("cannot open {}", path.display()))
}

/// The record is replaced by rename, so reading it needs no lock.
fn load(directory: &Path) -> Option<Record> {
    serde_json::from_slice(&fs::read(directory.join(RECORD)).ok()?).ok()
}

/// Holds `shared.lock` of a directory.
struct Guard {
    directory: PathBuf,
    _file: File,
}

impl Guard {
    fn take(directory: &Path) -> Result<Guard> {
        let file = lock_file(&directory.join("shared.lock"))?;
        flock(&file, FlockOperation::LockExclusive)?;
        Ok(Guard { directory: directory.to_owned(), _file: file })
    }

    fn load(&self) -> Option<Record> {
        load(&self.directory)
    }

    fn save(&self, record: &Record) -> Result<()> {
        let temporary = self.directory.join(format!("{RECORD}.new"));
        fs::write(&temporary, serde_json::to_vec(record)?)?;
        fs::rename(temporary, self.directory.join(RECORD))?;
        Ok(())
    }

    fn remove(&self) {
        let _ = fs::remove_file(self.directory.join(RECORD));
    }
}

/// One session's use of the shared helpers; dropping it stops them if no other session uses them.
pub struct Lease {
    /// The directory, reached through an open handle, since its path in a Darling prefix runs
    /// through /proc/PID/root, which stops resolving when another session shuts that Darling down.
    directory: PathBuf,
    _handle: File,
    users: Option<File>,
}

impl Lease {
    pub fn alive(&self) -> bool {
        load(&self.directory).is_some_and(|record| record.alive(&self.directory))
    }
}

impl Drop for Lease {
    fn drop(&mut self) {
        let Ok(guard) = Guard::take(&self.directory) else { return };
        // flock(2) locks belong to the open file description, which a child that another thread is
        // starting also holds until it execs; closing our descriptor would leave the shared lock in place.
        if let Some(users) = self.users.take() {
            let _ = flock(&users, FlockOperation::Unlock);
        }
        let Ok(users) = lock_file(&self.directory.join("users.lock")) else { return };
        if flock(&users, FlockOperation::NonBlockingLockExclusive).is_ok() {
            if let Some(record) = guard.load() {
                record.stop(&self.directory);
            }
            guard.remove();
        }
    }
}

/// Attaches to the helpers in DIRECTORY, or starts them with START, which adds every process it
/// starts to the record, even when it then fails.
pub fn attach(directory: &Path, start: impl FnOnce(&mut Record) -> Result<()>) -> Result<(Lease, BTreeMap<String, String>)> {
    let guard = Guard::take(directory)?;
    let record = match guard.load() {
        Some(record) if record.alive(directory) => record,
        stale => {
            // Helpers that lost one of their own are replaced; their sessions lose web views either way.
            if let Some(record) = stale {
                record.stop(directory);
                guard.remove();
            }
            let mut record = Record::default();
            if let Err(error) = start(&mut record) {
                record.stop(directory);
                return Err(error);
            }
            guard.save(&record)?;
            record
        }
    };
    let users = lock_file(&directory.join("users.lock"))?;
    flock(&users, FlockOperation::LockShared)?;
    let handle = OpenOptions::new()
        .read(true)
        .custom_flags(libc::O_DIRECTORY | libc::O_CLOEXEC)
        .open(directory)
        .with_context(|| format!("cannot open {}", directory.display()))?;
    let directory = PathBuf::from(format!("/proc/self/fd/{}", handle.as_raw_fd()));
    Ok((Lease { directory, _handle: handle, users: Some(users) }, record.environment))
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::os::unix::process::CommandExt;
    use std::process::{Command, Stdio};
    use std::sync::{Arc, Barrier};

    fn directory(name: &str) -> PathBuf {
        let path = std::env::temp_dir().join(format!("pomlet-shared-test-{}-{name}", std::process::id()));
        let _ = fs::remove_dir_all(&path);
        fs::create_dir_all(&path).unwrap();
        path
    }

    /// Starts a fake helper in its own process group and counts the starts in DIRECTORY/starts.
    fn start_fake(directory: &Path) -> impl FnOnce(&mut Record) -> Result<()> + '_ {
        move |record| {
            let mut starts = OpenOptions::new().create(true).append(true).open(directory.join("starts"))?;
            std::io::Write::write_all(&mut starts, b"x\n")?;
            let child = Command::new("sleep").arg("60").process_group(0).stdin(Stdio::null()).spawn()?;
            record.processes.push(Process::new(child.id()).unwrap());
            fs::write(directory.join("helper.sock"), "")?;
            record.files.push("helper.sock".into());
            record.environment.insert("HELPER".into(), "socket".into());
            Ok(())
        }
    }

    fn starts(directory: &Path) -> usize {
        fs::read_to_string(directory.join("starts")).map(|text| text.lines().count()).unwrap_or(0)
    }

    fn record(directory: &Path) -> Record {
        serde_json::from_slice(&fs::read(directory.join(RECORD)).unwrap()).unwrap()
    }

    #[test]
    fn helpers_outlive_the_first_session_and_stop_with_the_last() {
        let directory = directory("lifetime");
        let (first, environment) = attach(&directory, start_fake(&directory)).unwrap();
        let (second, _) = attach(&directory, start_fake(&directory)).unwrap();
        let helper = record(&directory).processes[0];
        assert_eq!(environment.get("HELPER").map(String::as_str), Some("socket"));
        assert_eq!(starts(&directory), 1);

        drop(first);
        assert!(helper.alive());
        assert!(second.alive());

        drop(second);
        assert!(!helper.alive());
        assert!(!directory.join(RECORD).exists());
        fs::remove_dir_all(directory).unwrap();
    }

    #[test]
    fn the_last_session_stops_the_helpers_after_their_path_is_gone() {
        let directory = directory("unreachable");
        let (lease, _) = attach(&directory, start_fake(&directory)).unwrap();
        let helper = record(&directory).processes[0];
        let moved = directory.with_extension("moved");
        fs::rename(&directory, &moved).unwrap();

        drop(lease);
        assert!(!helper.alive());
        assert!(!moved.join(RECORD).exists());
        fs::remove_dir_all(moved).unwrap();
    }

    #[test]
    fn the_last_session_stops_the_helpers_while_a_starting_child_holds_its_lock() {
        let directory = directory("inherited");
        let (lease, _) = attach(&directory, start_fake(&directory)).unwrap();
        let helper = record(&directory).processes[0];
        // A child between fork and exec holds a duplicate of every descriptor, like this one.
        let inherited = lease.users.as_ref().unwrap().try_clone().unwrap();

        drop(lease);
        assert!(!helper.alive());
        drop(inherited);
        fs::remove_dir_all(directory).unwrap();
    }

    #[test]
    fn concurrent_sessions_start_the_helpers_once() {
        let directory = directory("concurrent");
        let barrier = Arc::new(Barrier::new(4));
        let sessions: Vec<_> = (0..4)
            .map(|_| {
                let (directory, barrier) = (directory.clone(), barrier.clone());
                std::thread::spawn(move || {
                    barrier.wait();
                    attach(&directory, start_fake(&directory)).unwrap().0
                })
            })
            .collect();
        let leases: Vec<Lease> = sessions.into_iter().map(|thread| thread.join().unwrap()).collect();
        let helper = record(&directory).processes[0];
        assert_eq!(starts(&directory), 1);

        drop(leases);
        assert!(!helper.alive());
        fs::remove_dir_all(directory).unwrap();
    }

    #[test]
    fn dead_helpers_are_replaced() {
        let directory = directory("replaced");
        let (lease, _) = attach(&directory, start_fake(&directory)).unwrap();
        let helper = record(&directory).processes[0];
        // SAFETY: kill(2) takes no pointers; the fake helper leads its own process group.
        unsafe { libc::kill(-helper.pid, libc::SIGKILL) };
        while helper.alive() {
            sleep(Duration::from_millis(20));
        }
        assert!(!lease.alive());

        let (again, _) = attach(&directory, start_fake(&directory)).unwrap();
        assert_eq!(starts(&directory), 2);
        assert!(again.alive());
        drop((lease, again));
        fs::remove_dir_all(directory).unwrap();
    }

    #[test]
    fn helpers_whose_socket_is_gone_are_replaced() {
        let directory = directory("socket");
        let (lease, _) = attach(&directory, start_fake(&directory)).unwrap();
        let helper = record(&directory).processes[0];
        fs::remove_file(directory.join("helper.sock")).unwrap();

        let (again, _) = attach(&directory, start_fake(&directory)).unwrap();
        assert!(!helper.alive());
        assert_eq!(starts(&directory), 2);
        drop((lease, again));
        fs::remove_dir_all(directory).unwrap();
    }

    #[test]
    fn a_failed_start_stops_what_it_started() {
        let directory = directory("failed");
        let start = |record: &mut Record| {
            start_fake(&directory)(record)?;
            anyhow::bail!("the second helper failed")
        };
        assert!(attach(&directory, start).is_err());
        sleep(Duration::from_millis(50));
        assert_eq!(starts(&directory), 1);
        assert!(!directory.join(RECORD).exists());
        fs::remove_dir_all(directory).unwrap();
    }
}
