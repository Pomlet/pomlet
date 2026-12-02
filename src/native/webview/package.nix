{ lib, stdenv, rustPlatform, pkg-config, glib, webkitgtk_6_0, libX11, libxkbcommon }:

rustPlatform.buildRustPackage {
  pname = "pomlet-native-webview";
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
    install -Dm755 $release/darling-native-webview -t $out/libexec/pomlet
    install -Dm644 $release/libpomlet_passkey_extension.so -t $out/libexec/pomlet/web-process-extensions
    runHook postInstall
  '';

  meta = {
    description = "Native WebKitGTK views for Pomlet's Darling WebKit bridge";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
  };
}
