{ lib, rustPlatform, makeWrapper, dbus, podman, xdg-utils, desktop-file-utils, glib-networking
, webview, auth-session, keystore }:

rustPlatform.buildRustPackage {
  pname = "oriel";
  version = "0.1.0";

  src = lib.fileset.toSource {
    root = ../src/native/launcher;
    fileset = lib.fileset.unions [ ../src/native/launcher/Cargo.toml ../src/native/launcher/Cargo.lock ../src/native/launcher/src ];
  };
  cargoLock.lockFile = ../src/native/launcher/Cargo.lock;
  nativeBuildInputs = [ makeWrapper ];

  postInstall = ''
    wrapProgram $out/bin/oriel \
      --prefix PATH : ${lib.makeBinPath [ dbus ]} \
      --suffix PATH : ${lib.makeBinPath [ podman xdg-utils desktop-file-utils ]} \
      --set ORIEL_COMMAND $out/bin/oriel \
      --set-default ORIEL_LIBEXEC ${webview}/libexec/oriel \
      --set-default ORIEL_WEBVIEW_HELPER ${webview}/libexec/oriel/darling-native-webview \
      --set-default ORIEL_AUTH_HELPER ${auth-session}/bin/oriel-auth-session \
      --set-default ORIEL_KEYSTORE_HELPER ${keystore}/bin/oriel-keystore \
      --set-default ORIEL_GIO_MODULES ${glib-networking}/lib/gio/modules
  '';

  meta = {
    description = "Run macOS applications such as Microsoft Word for Mac on Linux through the Oriel Darling runtime";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
    mainProgram = "oriel";
  };
}
