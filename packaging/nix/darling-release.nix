# The released Darling archive (dist/darling/pack.sh), runnable on the host: its Linux programs find
# the libraries they link and Darling's Mach-O bridges load in Nix. The hash is the archive's
# `nix hash file --sri`.
{ lib, stdenv, callPackage, fetchurl, autoPatchelfHook, zstd, openssl, zlib }:

let
  version = "0.1.0";
in
stdenv.mkDerivation {
  pname = "pomlet-darling";
  inherit version;
  src = fetchurl {
    url = "https://github.com/pomlet/pomlet/releases/download/v${version}/pomlet-darling-${version}-x86_64.tar.zst";
    hash = "sha256-Vm8pLygUf77n77JExRqP1o5XZDti25QChLsAcSKrB3k=";
  };
  nativeBuildInputs = [ autoPatchelfHook zstd ];
  buildInputs = [ stdenv.cc.cc.lib openssl zlib ];
  runtimeDependencies = callPackage ./bridged-libraries.nix { };

  # Only Linux programs and the libraries the archive carries: macOS binaries stay as they are.
  dontConfigure = true;
  dontBuild = true;
  dontFixup = true;
  installPhase = ''
    runHook preInstall
    cp -a usr $out
    system=$out/libexec/darling
    # The archive bundles libraries that Nix's versions do not replace, such as libxml2 2.15.
    addAutoPatchelfSearchPath $system/usr/libexec/darling/lib
    for path in bin/mldr usr/libexec/darling/mldr usr/libexec/darling/lib Library/Developer/DarlingCLT/usr/bin/ld; do
      [ ! -e $system/$path ] || autoPatchelf $system/$path
    done
    autoPatchelf $out/bin
    runHook postInstall
  '';

  meta = {
    description = "Darling, the macOS translation layer, as built for Pomlet";
    license = lib.licenses.gpl3Only;
    platforms = [ "x86_64-linux" ];
  };
}
