{ lib, stdenv, cmake, pkg-config, glib, python3, dbus }:

stdenv.mkDerivation {
  pname = "pomlet-auth-session";
  version = "0.1.0";

  src = lib.cleanSource ./.;
  nativeBuildInputs = [ cmake pkg-config ];
  buildInputs = [ glib ];
  nativeCheckInputs = [ python3 dbus ];
  enableParallelBuilding = false;
  doCheck = true;

  checkPhase = ''
    runHook preCheck
    ctest --output-on-failure
    runHook postCheck
  '';

  meta = {
    description = "Pomlet system-browser authentication and D-Bus callback broker";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
    mainProgram = "pomlet-auth-session";
  };
}
