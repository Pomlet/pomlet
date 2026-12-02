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

Both controls were compiled against the macOS 26.2 SDK and executed in a separate
Darling container with a private prefix. Baseline exclusive rename failed with
unimplemented syscall 488. Baseline Trash passed ordinary moves but failed its
exact-content assertion after simultaneous same-name moves. The candidate passed
both SDK behavioral controls. Loader logs identified the actual
`/usr/lib/system/libsystem_kernel.dylib` candidate UUID
`75CB99F2-8706-3BD4-B4BE-0266D7B2E639` and CarbonCore candidate UUID
`5E5845DC-DE2F-3BDC-9E27-24854D4C7514`; these were complete providers, not a mock
or a replacement API injected into the fixture.

The files used Darling's existing saved-reference fallback on the private
container overlay filesystem. On the host-backed test directory, the preexisting
FSRef handle-to-path backend aborted through the obsolete LKM API before the
Trash operation could be exercised. The subsequent descriptor-backed FSRef
change in `core-services-fsref-host-files.md` closes this host-backed resolution
failure and passes the same Trash and rename controls on the host filesystem.
The primitive SDK setup uses an absolute symlink path because the existing
Darling `symlinkat` implementation ignores its supplied directory FD; it verifies
the symlink exists in the intended directory before testing exclusive rename.
Native macOS execution and general FSRef support on exportable host filesystems
were not verified. No user documents, canonical prefix files or Word processes
were changed by the test.
