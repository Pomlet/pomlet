{ lib, craneLib, runCommand, makeWrapper, dbus, podman, xdg-utils, desktop-file-utils, glib-networking
, webview, auth-session, keystore, darling ? null }:

let
  commonArgs = {
    pname = "oriel";
    version = "0.1.0";
    src = lib.fileset.toSource {
      root = ../src/native/launcher;
      fileset = lib.fileset.unions [ ../src/native/launcher/Cargo.toml ../src/native/launcher/Cargo.lock ../src/native/launcher/src ];
    };
    strictDeps = true;
  };

  # The launcher's crates build once per Cargo.lock, and the launcher does not rebuild when Darling or the
  # application layers change: only the wrapper below names them.
  launcher = craneLib.buildPackage (commonArgs // { cargoArtifacts = craneLib.buildDepsOnly commonArgs; });
in
runCommand "oriel-0.1.0" {
  nativeBuildInputs = [ makeWrapper ];
  passthru = { inherit launcher; };
  meta = {
    description = "Run macOS applications on Linux through the Oriel Darling runtime";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
    mainProgram = "oriel";
  };
} ''
  install -Dm644 ${../src/native/launcher/data/oriel-installer.desktop} $out/share/applications/oriel-installer.desktop
  substituteInPlace $out/share/applications/oriel-installer.desktop --replace-fail "Exec=oriel " "Exec=$out/bin/oriel "
  # Distribution defaults, below any choice the user makes: packages open in the installer.
  { echo "[Default Applications]"; printf "%s\n" ${lib.concatMapStringsSep " " (type: "${type}=oriel-installer.desktop") [ "application/x-xar" "application/vnd.apple.installer+xml" "application/x-apple-diskimage" ]}; } > $out/share/applications/mimeapps.list

  makeWrapper ${launcher}/bin/oriel $out/bin/oriel \
    --inherit-argv0 \
    --prefix PATH : ${lib.makeBinPath ([ dbus ] ++ lib.optional (darling != null) darling)} \
    --suffix PATH : ${lib.makeBinPath [ podman xdg-utils desktop-file-utils ]} \
    --set ORIEL_COMMAND $out/bin/oriel \
    --set-default ORIEL_LIBEXEC ${webview}/libexec/oriel \
    --set-default ORIEL_WEBVIEW_HELPER ${webview}/libexec/oriel/darling-native-webview \
    --set-default ORIEL_AUTH_HELPER ${auth-session}/bin/oriel-auth-session \
    --set-default ORIEL_KEYSTORE_HELPER ${keystore}/bin/oriel-keystore \
    --set-default ORIEL_GIO_MODULES ${glib-networking}/lib/gio/modules
''
