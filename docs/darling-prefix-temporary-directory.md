# Prefix temporary directory

The launcher ensures `/private/var/tmp` exists with sticky mode 1777 after
checking prefix ownership and before starting the runtime. This also covers
prepopulated `DARLING_NOOVERLAYFS` prefixes, which skip new-prefix setup.

Filesystem operations use the original caller's effective UID/GID. The final
directory is opened without following a symlink; its permissions are inspected
and changed through that descriptor only when needed. An already correct
root-owned 1777 directory is usable without changing its owner. An unowned
directory with incorrect permissions fails rather than elevating access.
Launcher credentials are restored before continuing.

`tools/build-startup-prefix-tests` compiles a native Linux test entry point
including the actual launcher source; dead sections remove runtime startup.
It exercises only disposable owned directories. It checks creation, permission
repair, preserved files, final-symlink/non-directory rejection and credential
restoration. Root inside an isolated user namespace additionally verifies
unprivileged creation, protected-parent rejection and root-owned directory
handling. The full launcher was also tested with `--help` on a prepopulated
NOOVERLAY prefix, creating mode 1777 without starting a daemon.

The missing directory previously prevented launchd's control socket creation.
Creating it and loading the existing FileCoordination plist registers the real
service and lets an SDK coordinated read reach its accessor. Service registration and
accessor lifetime are separate from this directory prerequisite.
