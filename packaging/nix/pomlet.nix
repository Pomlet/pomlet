{ lib, craneLib, runCommand, makeWrapper, dbus, podman, xdg-utils, desktop-file-utils, glib-networking
, webview, auth-session, keystore, darling ? null }:

let
  commonArgs = {
    pname = "pomlet";
    version = "0.1.0";
    src = lib.fileset.toSource {
      root = ../../src/native/launcher;
      fileset = lib.fileset.unions [ ../../src/native/launcher/Cargo.toml ../../src/native/launcher/Cargo.lock ../../src/native/launcher/src ];
    };
    strictDeps = true;
  };

  # The launcher's crates build once per Cargo.lock, and the launcher does not rebuild when Darling or the
  # application layers change: only the wrapper below names them.
  launcher = craneLib.buildPackage (commonArgs // { cargoArtifacts = craneLib.buildDepsOnly commonArgs; });
in
runCommand "pomlet-0.1.0" {
  nativeBuildInputs = [ makeWrapper ];
  passthru = { inherit launcher; };
  meta = {
    description = "Run macOS applications on Linux through the Pomlet Darling runtime";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
    mainProgram = "pomlet";
  };
} ''
  install -Dm644 ${../../src/native/launcher/data/pomlet-installer.desktop} $out/share/applications/pomlet-installer.desktop
  substituteInPlace $out/share/applications/pomlet-installer.desktop --replace-fail "Exec=pomlet " "Exec=$out/bin/pomlet "
  # Distribution defaults, below any choice the user makes: packages open in the installer.
  { echo "[Default Applications]"; printf "%s\n" ${lib.concatMapStringsSep " " (type: "${type}=pomlet-installer.desktop") [ "application/x-xar" "application/vnd.apple.installer+xml" "application/x-apple-diskimage" ]}; } > $out/share/applications/mimeapps.list

  makeWrapper ${launcher}/bin/pomlet $out/bin/pomlet \
    --inherit-argv0 \
    --prefix PATH : ${lib.makeBinPath ([ dbus ] ++ lib.optional (darling != null) darling)} \
    --suffix PATH : ${lib.makeBinPath [ podman xdg-utils desktop-file-utils ]} \
    --set POMLET_COMMAND $out/bin/pomlet \
    --set-default POMLET_LIBEXEC ${webview}/libexec/pomlet \
    --set-default POMLET_WEBVIEW_HELPER ${webview}/libexec/pomlet/darling-native-webview \
    --set-default POMLET_AUTH_HELPER ${auth-session}/bin/pomlet-auth-session \
    --set-default POMLET_KEYSTORE_HELPER ${keystore}/bin/pomlet-keystore \
    --set-default POMLET_GIO_MODULES ${glib-networking}/lib/gio/modules
''
