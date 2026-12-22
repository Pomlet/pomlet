# Foundation file coordination

Synchronous coordinated access borrows its accessor for the duration of the
call. Only asynchronous requests copy their accessor into reply/operation
blocks. This keeps the synchronous Swift `NS_NOESCAPE` callback from surviving
its return, while preserving the asynchronous queue and capture ownership.
The change does not bypass coordination or fabricate grants.

Darling uses the real `com.apple.FileCoordination` service. A reachable service
must grant the intent and acknowledge completion. A prefix lacking
`/private/var/tmp` prevents launchd from creating its control socket, leaving the
installed service unregistered; the launcher now ensures that directory
(`darling-prefix-temporary-directory.md`). Existing
runtime service registration still needs the normal launchd job-loading path.

`tools/build-foundation-file-coordination-tests` builds public SDK fixtures
with the shared Darwin compiler configuration. Native `verify` runs safe
controls on files created and removed by the fixtures. Run the executables
separately in Darling with the selected Foundation and real service. The
synchronous fixture checks one accessor on its caller thread, real file bytes,
a nil error and completion before its deadline. The asynchronous fixture checks
the requested operation queue, one callback, retained captures across caller
pool drain and capture destruction afterward.

Failure propagation and the existing synchronous NSError out-parameter
ownership issue are separate work; this patch leaves those paths unchanged.

The native and Darling synchronous and asynchronous controls pass.
The asynchronous lifetime gate drains its waiting pool before checking capture
destruction: Darling's wait implementation creates an autoreleased operation
snapshot that legitimately retains the operation until that pool drains.
Cleanup uses checked POSIX unlink of the fixture's own file, independently of
Foundation's recursive file-removal implementation.
