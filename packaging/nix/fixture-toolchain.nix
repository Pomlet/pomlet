# Compiles and links Objective-C test fixtures for macOS on Linux, offline: clang, ld64.lld and the macOS SDK.
# The SDK holds only headers and .tbd stubs; they link against Darling's libraries at run time.
# x11-include has the Xlib headers for fixtures that look up Xlib functions at run time.
{ runCommand, runtimeShell, symlinkJoin, llvmPackages, lld, apple-sdk_26, libx11, xorgproto }:

let
  x11 = symlinkJoin { name = "fixture-x11-headers"; paths = [ libx11.dev xorgproto ]; };
in
runCommand "pomlet-fixture-toolchain" { } ''
  mkdir -p $out/bin
  ln -s ${lld}/bin/ld64.lld ${llvmPackages.llvm}/bin/dsymutil $out/bin/
  ln -s ${apple-sdk_26.src} $out/sdk
  ln -s ${x11}/include $out/x11-include

  # -B finds dsymutil, which clang runs after linking with -g.
  cat > $out/bin/clang <<SCRIPT
  #!${runtimeShell}
  exec ${llvmPackages.clang-unwrapped}/bin/clang -B $out/bin "\$@"
  SCRIPT
  chmod +x $out/bin/clang
''
