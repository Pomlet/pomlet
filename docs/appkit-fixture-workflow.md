# AppKit fixture workflow

`tests/appkit/suites.toml` sorts every `tests/appkit/NAME.m` fixture into one suite (layout, drawing, text,
controls, security, …), names what some fixtures need, and holds per-fixture compiler flags and argument
variants. A new fixture must be listed there; the runners refuse to start otherwise.

```nu
just test                          # every suite
just test layout text              # some suites
just test JSONFailure              # one fixture
just test security --with network  # include fixtures that need Internet access
just test --list controls          # show the selection and what is skipped
just test --build-only             # check that everything compiles
just appkit-test UntrustedCertificate /path/to/certificate.der
```

`just test` compiles the selection two at a time on the host, copies the binaries into the cohort once, then
runs them one after another with a 60-second limit each. It prints a line per run and leaves binaries, logs and
`status.tsv` in `build/appkit-tests` (`--out` elsewhere). Fixtures that need `office`, `network`, `x11`,
`wayland`, `driver` or `intree` are skipped unless granted with `--with`; naming a fixture grants its needs.

## Profile

Create `~/.config/pomlet/appkit-test.json` (or point `POMLET_TEST_PROFILE` at another file). `just
fixture-toolchain` builds the offline toolchain (clang, ld64.lld, the macOS 26.5 SDK and Xlib headers) with
Nix and prints the matching `build` section:

```json
{
  "build": {
    "environment": {
      "POMLET_SWIFT_CLANG": "/nix/store/…-pomlet-fixture-toolchain/bin/clang",
      "POMLET_DARWIN_SDK": "/nix/store/…-pomlet-fixture-toolchain/sdk",
      "POMLET_DARWIN_LINKER": "/nix/store/…-pomlet-fixture-toolchain/bin/ld64.lld"
    },
    "clang_flags": ["-idirafter", "/nix/store/…-pomlet-fixture-toolchain/x11-include"]
  },
  "runtime": {
    "prefix": "/absolute/path/to/test-prefix",
    "darling": "/absolute/path/to/bin/darling",
    "environment": {"DISPLAY": ":96"}
  }
}
```

`runtime.prefix` names a host prefix; an absent one is created on first use, and a non-setuid Darling runs
rootless. Use `"container": "NAME"` instead to run in a running Darling container with its prefix at
`/prefix`. `runtime.environment` is passed to every fixture; add `DYLD_*` paths only to test a candidate
provider that is not installed in the prefix. Point display variables at a private display
(`tools/private-display`); the caller's own `DISPLAY` and `WAYLAND_DISPLAY` never reach a prefix run. Set
`POMLET_PRIVATE_XVFB=1` there to let fixtures that move the pointer run.

A `build.image` (with `mounts`) builds inside that container image instead of on the host, for toolchains that
only exist there.

To build without running, `just appkit-build NAME output-directory` uses the same Darwin compiler environment;
on a Mac the shared helper uses Xcode, and `POMLET_SWIFT_MODE=verify` also executes the native binary.
