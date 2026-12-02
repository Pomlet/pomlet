{ lib, rustPlatform, pkg-config, libsecret, glib }:

rustPlatform.buildRustPackage {
  pname = "pomlet-keystore";
  version = "0.1.0";

  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [ ./Cargo.toml ./Cargo.lock ./src ./protocol ];
  };
  cargoLock.lockFile = ./Cargo.lock;
  nativeBuildInputs = [ pkg-config ];
  buildInputs = [ libsecret glib ];

  meta = {
    description = "Keeps the keychain class keys of Pomlet's Darling runtime in the Linux Secret Service";
    license = lib.licenses.gpl3Plus;
    platforms = lib.platforms.linux;
    mainProgram = "pomlet-keystore";
  };
}
