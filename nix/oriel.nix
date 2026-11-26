{ lib, stdenvNoCC, makeWrapper, python3, dbus, podman, glib-networking, libX11, libXcomposite
, webview, auth-session, keystore }:

stdenvNoCC.mkDerivation {
  pname = "oriel";
  version = "0.1.0";

  src = lib.fileset.toSource {
    root = ../tools;
    fileset = lib.fileset.unions (map (name: ../tools + "/${name}") [
      "oriel" "word-session" "word_x11.py" "word_keychain.py" "auth-session-broker" "oriel-bus.conf"
    ]);
  };
  nativeBuildInputs = [ makeWrapper ];

  installPhase = ''
    runHook preInstall
    mkdir -p $out/share/oriel/tools
    cp -r . $out/share/oriel/tools
    makeWrapper ${python3.interpreter} $out/bin/oriel \
      --add-flags $out/share/oriel/tools/oriel \
      --prefix PATH : ${lib.makeBinPath [ dbus ]} \
      --suffix PATH : ${lib.makeBinPath [ podman ]} \
      --set ORIEL_COMMAND $out/bin/oriel \
      --set-default ORIEL_LIBEXEC ${webview}/libexec/oriel \
      --set-default ORIEL_WEBVIEW_HELPER ${webview}/libexec/oriel/darling-native-webview \
      --set-default ORIEL_AUTH_HELPER ${auth-session}/bin/oriel-auth-session \
      --set-default ORIEL_KEYSTORE_HELPER ${keystore}/bin/oriel-keystore \
      --set-default ORIEL_GIO_MODULES ${glib-networking}/lib/gio/modules \
      --set-default ORIEL_X11_LIBRARY ${libX11}/lib/libX11.so.6 \
      --set-default ORIEL_XCOMPOSITE_LIBRARY ${libXcomposite}/lib/libXcomposite.so.1
    runHook postInstall
  '';

  meta = {
    description = "Run Microsoft Word for Mac on Linux through the Oriel Darling runtime";
    platforms = lib.platforms.linux;
    mainProgram = "oriel";
  };
}
