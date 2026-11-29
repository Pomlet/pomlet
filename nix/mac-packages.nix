# installs macOS packages into a read-only Darling system root.
# Apple's installer runs inside Darling during the build, so package scripts run as on macOS. The
# files the install writes are merged onto a copy of Darling's root, because the launcher finds its
# root next to itself; the result replaces `darling`, and users' prefixes keep only their own state.
{ lib, runCommand, rsync, darling, packages, name ? "oriel-darling-apps" }:

let
  # State of the build's own prefix that Darling's services update while the installer runs.
  transient = [
    "./Users/*" "./private/tmp/*" "./private/var/tmp/*" "./private/var/run/*" "./private/var/log/*"
    "./private/var/folders/*" "./private/var/db/launchd.db/*" "./private/var/db/launchservices.db*"
    "./private/var/db/mds/*" "./private/var/db/*.lock" "./private/var/protected/*" "./private/etc/memberd.conf"
    "./Library/Keychains/*" "./Library/Caches/*" "./Library/Logs/*" "./var/*" "./tmp/*" "./.*"
  ];
in
runCommand name {
  nativeBuildInputs = [ rsync ];
  passthru = { inherit darling packages; };
  meta.license = lib.licenses.unfree;
} ''
  export HOME=$TMPDIR/home DPREFIX=$TMPDIR/prefix DARLING_ROOTLESS=1
  mkdir -p $HOME
  ${darling}/bin/darling shell /usr/bin/true < /dev/null

  # Extracted files keep their payload's modification times; their change times are new.
  touch $TMPDIR/before
  sleep 1
  ${lib.concatMapStrings (package: ''
    ${darling}/bin/darling shell /usr/sbin/installer -pkg /Volumes/SystemRoot${package} -target / < /dev/null
  '') packages}
  ${darling}/bin/darling shutdown

  cp -a ${darling} $out
  chmod -R u+w $out
  (cd $DPREFIX && find . \( -type f -o -type l \) -cnewer $TMPDIR/before \
    ${lib.concatMapStringsSep " " (path: "-not -path ${lib.escapeShellArg path}") transient} -print0) \
    | rsync -a --from0 --files-from=- $DPREFIX/ $out/libexec/darling/
''
