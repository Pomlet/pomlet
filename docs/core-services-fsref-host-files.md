# Process-local FSRefs on host filesystems

`FSPathMakeRef` and `FSRefMakePath` now use the existing saved-reference registry
on every filesystem. Each entry holds an `O_PATH | O_CLOEXEC` descriptor and its
Linux device/inode identity. These descriptors require path traversal access,
not file read access or handle-opening capabilities. Existing virtual-root helpers
resolve the path and recover the descriptor's current name after a rename.
The recovered path must still identify the same device/inode. Deleted or replaced
entries, invalid indices, wrong owners and expired generations return an error;
no resolution falls through to the obsolete LKM handle-to-path call.

Repeated references to one identity reuse its entry. The registry retains the
existing limit of 200 distinct identities per process; creating another identity
evicts the oldest slot, closes its descriptor and expires the old generation.
Generation numbers do not wrap into reusable tokens. The real `libsimple_lock`
protects registry operations, replacing the old weak no-op unfair-lock functions.
The opaque FSRef storage remains 80 bytes, checked when compiling both architectures.

The SDK control `tests/core-services/FSRefIdentity.c` was compiled with the macOS
26.2 SDK and executed in a separate Darling prefix backed by the host filesystem.
Before the change, the first file/path roundtrip reached obsolete LKM call 4157
and aborted. The candidate passed ordinary file and directory roundtrips, an
original reference following `FSRenameUnicode`, refusal after unlink and pathname
replacement, leaf symlink follow/do-not-follow semantics, eight concurrent reference
creations, 250 references to one identity without eviction, safe expiration after
201 distinct identities, and rejection of an invalid reference. Loader evidence
identified the complete `/usr/lib/system/libsystem_kernel.dylib` provider UUID
`F5FCB8CE-A274-3CD5-84CE-F26F44A89606`.

The prior unchanged Trash and exclusive-rename SDK controls also passed on the
host-backed directory with the descriptor backend. The files were not moved to an overlay
filesystem to avoid the failing handle backend. No user files, canonical prefix
or capabilities were changed.

The existing kernel fork path locks the registry before the Linux fork, unlocks
it in the parent and on errors, and closes/clears inherited entries and resets
the lock in the child before normal server checkin. Descriptor creation and
registration share that lock, so an in-flight descriptor cannot escape child
cleanup. Fresh child references work; inherited parent references are explicitly
rejected. Opaque references include the existing process-start identity returned
by `sys_proc_info(PROC_PIDUNIQIDENTIFIERINFO)` as well as the full PID and slot
generation, preventing ordinary PID reuse from attaching a token to another
live process's registry. No random identity or pthread initialization dependency
was introduced.

`FSRefFork.c` runs four threads repeatedly creating/resolving the same reference
while twelve public `fork()` calls create children. Each child confirms no inherited
descriptor identifies the test inode, rejects its parent's reference, and creates
and resolves a fresh reference. The parent remains able to use its original
reference. A separate real kernel failure uses a temporarily lowered process
limit and `syscall(SYS_fork)`; it returns `EAGAIN`, then another reference lookup
succeeds. The generic syscall entry exercises the same kernel fork slot without
client atfork handlers that themselves may need resources. This control passed
with the actual complete candidate kernel.

These references remain process-local and bounded to 200 distinct identities.
Native macOS persistent references, cross-process or exec transfer, arbitrary
filesystem changes during lookup, and general application file open/save are
not established. Returning a path is a snapshot, not a guarantee against a later
rename or replacement before a consumer opens it. Word's file open/save workflow
must be revalidated separately after deployment. Native macOS comparison was not
run. A public libc `fork()` under the forced zero-process limit stalled separately;
its client handler/wrapper behavior is outside this FSRef change.
