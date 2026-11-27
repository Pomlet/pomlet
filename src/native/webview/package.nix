{ lib, stdenv, cmake, pkg-config, glib, webkitgtk_6_0, json-glib, libX11 }:

stdenv.mkDerivation {
  pname = "oriel-native-webview";
  version = "0.1.0";

  src = lib.cleanSource ./.;
  nativeBuildInputs = [ cmake pkg-config glib ];
  buildInputs = [ webkitgtk_6_0 json-glib libX11 ];
  # Integration tests need Xvfb and a display; run them with ctest outside the sandbox.
  cmakeFlags = [ "-DBUILD_TESTING=OFF" ];
  enableParallelBuilding = true;

  meta = {
    description = "Native WebKitGTK views for Oriel's Darling WebKit bridge";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
  };
}
