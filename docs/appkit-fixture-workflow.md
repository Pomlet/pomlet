# AppKit fixture workflow

Run a standalone `tests/appkit/NAME.m` fixture against the active Darling provider
cohort:

```nu
just appkit-test ImageViewContentTint
```

The command reuses `tools/lib/darwin-swift-build`, builds only the requested
fixture in the cached container image, copies it into a unique runtime directory,
and removes that directory after execution. It propagates compilation and fixture
failures. It does not rebuild frameworks, download toolchains, restart containers,
or change workspaces. Each invocation recompiles the small fixture; SwiftPM and
CMake continue to own provider incrementality.

Create `~/.config/oriel/appkit-test.json` (or set `ORIEL_TEST_PROFILE` to another
file). Keep machine paths and the active provider cohort in this local profile:

```json
{
  "build": {
    "image": "localhost/oriel-darling-build:latest",
    "mounts": {
      "/toolchain": "/absolute/path/to/provisioned-toolchain",
      "/linker": "/absolute/path/to/darwin-linker",
      "/nix/store": "/nix/store"
    },
    "environment": {
      "ORIEL_SWIFTC": "/toolchain/toolchain/usr/bin/swiftc",
      "ORIEL_DARWIN_SDK": "/toolchain/MacOSX26.2.sdk",
      "ORIEL_SWIFT_RESOURCE_DIR": "/toolchain/darwin-resource",
      "ORIEL_DARWIN_LINKER": "/linker/ld64.lld"
    }
  },
  "runtime": {
    "container": "oriel-darling-baseline",
    "environment": {
      "DISPLAY": ":0",
      "DYLD_FRAMEWORK_PATH": "/private/var/oriel-tests/your-candidate",
      "DYLD_LIBRARY_PATH": "/usr/local/lib/oriel-test:/usr/lib/swift"
    }
  }
}
```

Copy the complete environment of the provider cohort you intend to test,
including any required `DYLD_INSERT_LIBRARIES`. The example paths alone do not
describe the current Word cohort. The runtime must already be running and have
the provider files installed. The builder uses two CPU cores, a two-CPU quota,
3 GiB RAM, no network, and the shared `/tmp/oriel-word-compat-build.lock`.
Runtime resource limits remain those of the existing container.

To run fixtures in a host prefix, as `oriel setup --host` creates one, replace
`container` with `"prefix": "/absolute/path/to/prefix"` and optionally
`"darling": "/absolute/path/to/bin/darling"`. A non-setuid Darling runs rootless.
Host fonts then take part in text tests.

For a fixture needing command-line arguments, invoke the tool directly:

```nu
python3 tools/run-appkit-test FixtureName argument
```

To build without staging, use `just appkit-build NAME output-directory` with the
existing Darwin compiler environment. On a Mac the shared helper uses Xcode.
Use `ORIEL_SWIFT_MODE=verify` there to execute the native binary after compilation.
The generic builder supports standalone Objective-C fixtures linked only to
AppKit; fixtures with extra sources or frameworks retain their dedicated builds.
