# Captures what installing macOS packages writes, as a system root component.
# Apple's installer runs inside Darling during the build, so package scripts run as on macOS. The
# output holds only the files the install wrote, with identical copies (packages that copy shared
# frameworks into each app) collapsed into relative links. `just app-layer` adds it to the store
# again as a plain path, which no longer depends on Darling, so a Darling update never reinstalls.
{ lib, runCommand, rsync, python3, darling, packages, name ? "pomlet-app-layer" }:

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
  nativeBuildInputs = [ rsync python3 ];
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

  mkdir $out
  (cd $DPREFIX && find . \( -type f -o -type l \) -cnewer $TMPDIR/before \
    ${lib.concatMapStringsSep " " (path: "-not -path ${lib.escapeShellArg path}") transient} -print0) \
    | rsync -a --from0 --files-from=- $DPREFIX/ $out/
  python3 ${./dedup-links.py} $out
''
