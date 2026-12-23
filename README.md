# Pomlet

Pomlet runs macOS applications on Linux.
It started as a fork of [Darling](https://github.com/darlinghq/darling).

[![Pomlet trailer](docs/trailer.jpg)](https://pomlet.github.io/pomlet/media/trailer-full.mp4)

## Status

Tested applications (x86_64):

| Application | Version | Works |
|---|---|---|
| Microsoft Word | 16.115 | Starts, opens and edits documents, formatting and every ribbon tab |
| Microsoft PowerPoint | 16.115 | Starts, opens and edits presentations, context menus, transitions and animations |
| FL Studio | 2026 (26.2.1) | Starts and shows the channel rack, mixer and playlist with OpenGL; drag and drop from the browser adds channels |

## Setup

Clone the source; every setup builds from it:

```nu
git clone --recurse-submodules https://github.com/pomlet/pomlet.git
cd pomlet
```

The distribution packages and the Nix flake install the `pomlet` launcher;
Darling then runs in a Podman container. `just native-source` packs the
launcher's source into `build/dist` for the packages and needs Cargo and
[Just](https://just.systems).

<details>
<summary>Arch Linux</summary>

```nu
just native-source
cp dist/arch/PKGBUILD build/dist/
cd build/dist
makepkg --syncdeps --install --skipchecksums
```

</details>

<details>
<summary>Debian 13 and Ubuntu 26.04</summary>

```nu
just native-source
cd build/dist
tar -xzf pomlet-native-0.1.0.tar.gz
cp -r ../../dist/debian pomlet-native-0.1.0/
cd pomlet-native-0.1.0
sudo apt install devscripts equivs
sudo mk-build-deps --install --remove debian/control
dpkg-buildpackage -b -us -uc
sudo apt install ../pomlet_0.1.0-1_amd64.deb
```

</details>

<details>
<summary>Fedora</summary>

```nu
just native-source
sudo dnf install rpm-build "dnf-command(builddep)"
sudo dnf builddep dist/rpm/pomlet.spec
rpmbuild -bb --define $"_sourcedir ($env.PWD)/build/dist" dist/rpm/pomlet.spec
sudo dnf install ~/rpmbuild/RPMS/x86_64/pomlet-0.1.0-1.*.rpm
```

</details>

<details>
<summary>Gentoo</summary>

`dist/gentoo` is an overlay with `app-emulation/pomlet`:

```nu
just native-source
sudo cp build/dist/pomlet-native-0.1.0.tar.gz (portageq distdir)
$"[pomlet]\nlocation = ($env.PWD)/dist/gentoo\n" | sudo tee /etc/portage/repos.conf/pomlet.conf
sudo ebuild dist/gentoo/app-emulation/pomlet/pomlet-0.1.0.ebuild manifest
sudo emerge --ask --autounmask=y --autounmask-continue app-emulation/pomlet
```

</details>

<details>
<summary>Nix</summary>

```nu
nix profile install .
```

</details>

After a package or the flake, build the runtime image (a few hours the first
time) and create the container, which is limited to 4 CPUs and 6 GiB
(`--cpus N --memory SIZE` change that):

```nu
just build-image
just build
just runtime-image
pomlet setup
```

<details>
<summary>Build it yourself</summary>

This runs Darling directly on the host instead of in a container, with no
resource limits, and needs Nix, Just and Podman:

```nu
just build-image
just build
just darling-nix
just pomlet-bundle result
nix profile install ./result
pomlet setup --host
```

The prefix is `~/.local/share/pomlet/prefix` unless `--prefix DIR` names
another.

</details>

Use `pomlet doctor` to verify your install.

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
