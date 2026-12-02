# Oriel

Oriel runs macOS applications on Linux. It is a fork of
[Darling](https://github.com/darlinghq/darling) packaged with Nix (or as a Podman container),
plus a launcher (`oriel`) and native sign-in helpers. It is self-distributed and
not affiliated with the Darling project.

## Status

Not usable end to end yet. Development targets Microsoft Word for Mac 16.115,
the only application tested so far: it starts, opens documents and draws its
windows; the interface is slow at fractional display scales, and sign-in,
licence activation and saving are unverified. Tested only on x86_64.
[docs/app-specific-hacks.md](docs/app-specific-hacks.md) lists what is still
special-cased for Office, and
[docs/word-compatibility.md](docs/word-compatibility.md) has the current
diagnosis.

## Requirements

- x86_64 Linux with unprivileged user namespaces
- A Wayland compositor or an X11 display. Applications use Wayland when they
  can; set `DARLING_APPKIT_BACKEND=x11` to use Xwayland
- Nix, Just, Git LFS and Podman (Podman compiles Darling in a container)
- About 30 GB of disk and a few hours for the first build
- The macOS installer `.pkg` of the application you want to run

## Setup

No prebuilt release exists, so you build Oriel yourself. The result is one Nix
package: the `oriel` launcher, Darling and your applications, installed into
your profile. The examples use `~/Downloads/App.pkg`.

Build Darling:

```nu
git clone --recurse-submodules https://github.com/pomlet/pomlet.git
cd oriel
just build-image
just build
just darling-nix
```

- `just build-image` builds the Podman image (Ubuntu 26.04 with clang 21) that
  compiles Darling.
- `just build` fetches the Git LFS files, then compiles Darling inside that
  image into `./build`. The first build takes hours; later ones are incremental.
- `just darling-nix` installs the built tree with Nix as a `darling` that runs
  on the host, at `build/runtime-nix/darling`.

Install the `.pkg` once into an app layer, a store path that survives Darling
rebuilds; `build/app-layers/` keeps it under the name of the `.pkg`:

```nu
just app-layer ~/Downloads/App.pkg
```

Join the launcher, Darling and the layer into one package and install it:

```nu
just oriel-bundle result build/app-layers/App
nix profile install ./result
```

Create the prefix and the desktop entries:

```nu
oriel setup --host
```

The prefix is `~/.local/share/oriel/prefix` unless `--prefix DIR` names
another. Applications see your files directly; there are no resource limits.
`oriel doctor` checks each part.

## Use

Start an application from the application menu, or open a document in the
application that owns its type; `--app` picks one by name or bundle identifier:

```nu
oriel open ~/report.txt
oriel open --app App
```

Links for the URL schemes an application declares open in it as well. The
first launch can take over a minute. Sign-in pages open in a separate web-view
window. You enter your credentials there; Oriel does not read or log them, and
the keychain keeps the sign-in ([docs/sign-in.md](docs/sign-in.md)).
`oriel stop` quits the running applications.

## Update

Pull, rebuild and replace the installed package; the app layer and the prefix
stay:

```nu
git pull --recurse-submodules
just build
just darling-nix
just oriel-bundle result build/app-layers/App
oriel stop
nix profile remove oriel
nix profile install ./result
```

## Container runtime

Instead of a host Darling, Oriel can run Darling in a Podman container
(4 CPUs, 6 GiB by default) with the volume `oriel-prefix`. Build the runtime
image and the launcher, then install the application into the container:

```nu
just build
just runtime-image
nix profile install .
oriel setup --pkg ~/Downloads/App.pkg
```

`setup` shares your home directory (`--share DIR` adds more; `--cpus` and
`--memory` change the limits), creates a keychain, installs the `.pkg` and adds
the desktop entries. Without `--pkg`, run `oriel install PKG` later.

## Configuration

The launcher reads `~/.config/oriel/profile.json`, which `setup` writes.
`runtime.environment` adds environment variables to every application.

Logs and browser storage are in `~/.local/state/oriel`.

## Uninstall

```nu
oriel uninstall
```

This removes the container, the desktop entry and the profile after asking.
It keeps the prefix (the `oriel-prefix` volume for the container runtime),
which holds the installed applications' data and documents saved inside it, and `~/.local/state/oriel`, which holds the
keychain unlock state, so a later `oriel setup` reuses them. `--purge` removes
both as well (with `--host`, the prefix directory instead of the volume);
`--yes` skips the question. The package stays; remove it with
`nix profile remove oriel`, and a runtime image with
`podman rmi localhost/oriel-runtime:latest`.

## Development

- `just --list` groups recipes into launcher, build, app-dev and test.
- `just oriel-package` builds the launcher alone as `./result`;
  `just oriel <command>` runs it from the source without the sign-in helpers.
- `just release VERSION` builds the runtime image and prints the push command;
  pin the pushed digest as `RELEASE_IMAGE` in
  `src/native/launcher/src/setup.rs`. `oriel setup
  --remote-image REF` pulls another image.
- The `app-dev` recipes inspect, launch, capture and trace one application on
  a private headless sway display (`just private-display`); the profile is
  `~/.config/oriel-dev/app.json`; its `applications.app` names the target and
  `applications.checkpoint` the doc `just app-handoff` prints.
- [docs/appkit-fixture-workflow.md](docs/appkit-fixture-workflow.md) covers
  SDK-built regression fixtures.
- [AGENTS.md](AGENTS.md) holds Darling's engineering
  rules (clean room, provenance, tests), which Oriel follows.

## License

Oriel's own components are MIT-licensed ([LICENSE-MIT](LICENSE-MIT)): the
launcher and native helpers in `src/native/launcher`, `src/native/webview`,
`src/native/auth-session` and `src/native/keystore`, the Auto Layout solver in
`src/external/cocotron/AppKit/LayoutEngine`, and the Nix packaging in
`nix/`. Darling and Oriel's changes to it are GNU GPL 3.0
([LICENSE](LICENSE)); submodules carry their own licenses. See
[THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).
