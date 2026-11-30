{ lib, stdenv, rustPlatform, pkg-config, glib, webkitgtk_6_0, libX11, libxkbcommon }:

rustPlatform.buildRustPackage {
  pname = "oriel-native-webview";
  version = "0.1.0";

  src = lib.cleanSource ./.;
  cargoLock.lockFile = ./Cargo.lock;
  cargoBuildFlags = [ "--workspace" ];
  nativeBuildInputs = [ pkg-config ];
  buildInputs = [ glib webkitgtk_6_0 libX11 libxkbcommon ];
  # Integration tests need Xvfb and a display; run them with ctest outside the sandbox.
  doCheck = false;

  # The helper loads extensions from a directory beside its own executable.
  installPhase = ''
    runHook preInstall
    release=target/${stdenv.hostPlatform.rust.cargoShortTarget}/release
    install -Dm755 $release/darling-native-webview -t $out/libexec/oriel
    install -Dm644 $release/liboriel_passkey_extension.so -t $out/libexec/oriel/web-process-extensions
    runHook postInstall
  '';

  meta = {
    description = "Native WebKitGTK views for Oriel's Darling WebKit bridge";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
  };
}
