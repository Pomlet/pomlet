# Pomlet

Pomlet runs macOS applications on Linux.
It started as a fork of [Darling](https://github.com/darlinghq/darling).

[![Pomlet trailer](docs/trailer.jpg)](docs/trailer.mp4)

## Status

Tested applications (x86_64):

| Application | Version | Works |
|---|---|---|
| Microsoft Word | 16.118 | Starts, opens documents and switches ribbon tabs; without a Microsoft 365 subscription, documents open read-only |
| Microsoft PowerPoint | 16.118 | Starts and opens presentations read-only; clicking a slide thumbnail doesn't switch slides yet |
| FL Studio | 2026 (26.2.1) | Starts and shows the channel rack, mixer and playlist with OpenGL; drag and drop from the browser adds channels |

## Install

Pomlet isn't released yet: these commands work from the first release on. Until then, build it
from source as described under [Development](#development).

On Ubuntu 24.04, Fedora 41 or Arch Linux:

```nu
curl -fsSL https://github.com/pomlet/pomlet/releases/latest/download/install.sh | sh
```

With Nix:

```nu
nix --extra-experimental-features 'nix-command flakes' profile install github:pomlet/pomlet
pomlet setup --host
```

`pomlet doctor` checks the install.

## Install applications

Double-click a `.pkg` or `.dmg` in your browser or file manager, or run:

```nu
pomlet install ~/Downloads/App.pkg
```

The application then appears normally.

## Configuration

The configuration is at `~/.config/pomlet/profile.json`.
`runtime.environment` adds environment variables to every application.

## Development

- `just --list` groups the recipes.
- `just build-image` builds the Podman image (Ubuntu 26.04 with clang 21) and
  `just build` compiles Darling in it into `./build`; `just build AppKit`
  builds only that target and what it needs, and `just swap CONTAINER
  src/external/cocotron/AppKit` installs that build directory into a running
  runtime container. `just runtime-image`
  packs that tree as the container runtime, `just darling-nix` as a host
  Darling.
- `just package` builds the launcher and helpers with Nix as `./result`;
  `just native-source` packs them with vendored crates as the source of the
  packages in `dist/`; `just pomlet <command>` runs the launcher from the
  source without the sign-in helpers.
- `just release VERSION REPOSITORY` builds the runtime image and prints the
  push command; pin the pushed digest as `RELEASE_IMAGE` in
  `src/native/launcher/src/setup.rs`. `pomlet setup --remote-image REF` pulls
  another image.
- The `app-dev` recipes inspect, launch, capture and trace one application on
  a private headless sway display (`just private-display`); the profile is
  `~/.config/pomlet-dev/app.json`; its `applications.app` names the target and
  `applications.checkpoint` the doc `just app-handoff` prints.
- [docs/appkit-fixture-workflow.md](docs/appkit-fixture-workflow.md) covers
  SDK-built regression fixtures.
- [AGENTS.md](AGENTS.md) holds Darling's engineering
  rules (clean room, provenance, tests), which Pomlet follows.

## License

Pomlet's own components are MIT-licensed ([LICENSE-MIT](LICENSE-MIT)).
Darling and Pomlet's changes to it are GNU GPL 3.0 ([LICENSE](LICENSE)).
Submodules carry their own licenses. See [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).
