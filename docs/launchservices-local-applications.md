# Local application URL launching

LaunchServices resolves a local .app bundle's owned executable URL to an
absolute filesystem path, then uses its shared private executable-path helper.
The previous implementation passed file:/// text as argv[0] and released a
borrowed CFURL string. Returned launched application URLs are retained for the
caller after successful loading.

The shared launcher owns UTF-8 argv/environment storage, inherits the current
environment when no dictionary is supplied, and sends real exec errors through
a close-on-exec pipe. It uses direct execve under the current credentials.
Executable access, pipe setup/fork errors, malformed binary execution and
allocation failures return errors. Setup/fork descriptors and failed children
are released. Public LSOpenApplication still resolves its FSRef first, then
uses the same executable-path helper.

The local URL path avoids two unavailable facilities: an Aqua launchd job-manager
session, and legacy FSRef name/handle syscalls. The original public FSRef path
still requires those old handle functions and remains unsupported in the current
runtime. This change does not repair that kernel dependency.

The native SDK fixture `tests/launchservices/LaunchServicesOpenApp.m` passes in
Darling against an isolated DYLD_FRAMEWORK_PATH. Actual disposable application processes wrote
markers; the fixture also checked owned output URLs, failed exec and inherited
or explicitly supplied UTF-8 environments. The fixture rejects embedded NUL in
arguments, environment keys and values with paramErr, plus empty keys and keys
containing equals signs. Checked unlink removes each old execution marker before
launch, so stale markers cannot satisfy execution proof.
`tests/launchservices/WorkspaceURLProbe.c` is the background executable.
App bundles use CFBundleExecutable=Probe, CFBundlePackageType=APPL and
NSBackgroundOnly=true, with no URL handler declarations or default associations.

Native Mac SSH LaunchServices returned -10810 and did not execute the disposable
application. Native app-launching success is unproven. Darling CFBundle lookup
also rejects the tested precomposed Unicode cafe-accent bundle name; ASCII names
with spaces pass. The existing kernel interprets printable files without a
shebang as shell scripts, even through execve. That kernel policy remains
unchanged; malformed binary bytes test the actual ENOEXEC path.
