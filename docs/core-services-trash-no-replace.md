# Trash moves preserve existing entries

`FSMoveObjectToTrashSync` now moves with Darwin `renamex_np(..., RENAME_EXCL)`.
Name collisions retry distinct `.PID.attempt` suffixes, up to 1,000 candidates.
Every attempt uses an atomic exclusive rename, including when an existing entry
is a dangling symlink. Errors other than `EEXIST` return immediately; exhaustion
returns `dupFNErr`. An unsupported kernel or filesystem never falls back to a
rename that can overwrite the destination.

The existing libc wrapper reaches `__renameatx_np`, syscall 488. The xnu
emulation provider now implements that slot using its existing virtual-root
path expansion and Linux `renameat2(RENAME_NOREPLACE)`. Flags zero retain plain
rename semantics; other extended modes return `EINVAL`.

`tools/build-core-services-trash-tests` compiles SDK consumers with assertions
enabled in both Debug and Release. `RenameExclusive` checks preserved file,
dangling-symlink and directory destinations, successful moves, relative directory
FDs and the existing replacement behavior for flags zero. Its primitive checks
can also run natively on macOS. `TrashNoReplace` requires `POMLET_DARLING=1` and
an existing disposable parent directory; it creates a fresh HOME containing
only its own files, checks eight simultaneous same-basename moves have distinct
results and exact contents, preserves existing base/PID documents and a dangling
suffix symlink, and checks ordinary moves with returned and omitted FSRefs.

Both controls are compiled against the macOS 26.2 SDK and run in a separate
Darling container with a private prefix. Previously, exclusive rename failed with
unimplemented syscall 488, and Trash passed ordinary moves but failed its
exact-content assertion after simultaneous same-name moves. Both SDK behavioral
controls now pass against the complete rebuilt libsystem_kernel and CarbonCore,
not a mock injected into the fixture.

The descriptor-backed FSRef registry in `core-services-fsref-host-files.md`
lets the same controls run on a host-backed directory as well as the container
overlay filesystem.
The primitive SDK setup uses an absolute symlink path because the existing
Darling `symlinkat` implementation ignores its supplied directory FD; it verifies
the symlink exists in the intended directory before testing exclusive rename.
Neither control has been run on native macOS, and general FSRef support on
exportable host filesystems is not verified.
