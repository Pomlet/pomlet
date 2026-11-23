# Oriel

Oriel runs Microsoft Word for Mac on Linux. It is a fork of
[Darling](https://github.com/darlinghq/darling) packaged as a Podman container,
plus a launcher (`oriel`) and native sign-in helpers. It is self-distributed and
not affiliated with the Darling project.

## Status

Not usable end to end yet. A runtime image built from this tree does not start
Word: dyld stops at `/usr/lib/swift/libswiftCoreFoundation.dylib` because the
Swift overlays are not built yet. Sign-in, licence activation, typing and saving
are unverified. Tested only with Word for Mac 16.113.4 on x86_64.
[docs/word-compatibility.md](docs/word-compatibility.md) has the current diagnosis.

## Requirements

- x86_64 Linux with Podman, Just and Python 3
- An X11 display (Xorg or Xwayland); `DISPLAY` must be set
- Nix, to build the launcher with its sign-in helpers
- The Word for Mac installer `.pkg`, downloaded from Microsoft

## Quick start

Build the runtime image. This compiles Darling in a container and takes hours:

```nu
git clone --recurse-submodules https://github.com/pomlet/pomlet.git
cd oriel
just build-image
just build
just runtime-image
```

Build the launcher and helpers, then create the container and install Word:

```nu
just oriel-package
./result/bin/oriel setup
./result/bin/oriel install ~/Downloads/Microsoft_Word_Installer.pkg
./result/bin/oriel desktop
./result/bin/oriel doctor
```

`setup` creates the container `oriel` (4 CPUs, 6 GiB) and the volume
`oriel-prefix`, and shares your home directory so Word can open files from it.
Use `--share DIR` to share more directories and `--cpus`/`--memory` to change
the limits. `desktop` adds Word to the application menu and to the file
associations for Word documents; `doctor` checks each part.

Start Word, optionally with a document:

```nu
./result/bin/oriel open ~/report.docx
```

The first launch can take over a minute. Sign in from Word itself; the page
appears in a native WebKit window or, for the system-browser flow, in your
default browser. You enter your credentials there; Oriel does not read or log
them. `oriel stop` quits Word.

Without Nix, `just oriel <command>` runs the launcher from the checkout, but
sign-in is unavailable until the helpers in `src/native/` are built.

## Configuration

The launcher reads `~/.config/oriel/word.json`, which `setup` writes. Optional
`word` keys:

- `executable`: the Word binary inside the prefix, when several are installed
- `workspace`: on Hyprland, the workspace for Word's windows (for example
  `oriel` or `special:oriel`); unset leaves placement to the desktop

Logs and browser storage are in `~/.local/state/oriel`.

## Uninstall

Word, its account data and documents saved inside the prefix are in the
`oriel-prefix` volume.

```nu
./result/bin/oriel stop
./result/bin/oriel desktop --remove
podman rm --force oriel
podman volume rm oriel-prefix
podman rmi localhost/oriel-runtime:latest
rm ~/.config/oriel/word.json
rm -r ~/.local/state/oriel
```

## Development

- `just --list` groups recipes into launcher, build, word-dev and test.
- [docs/word-compatibility.md](docs/word-compatibility.md) is the Word
  investigation checkpoint; `just word-handoff` prints it with live state.
- [docs/appkit-fixture-workflow.md](docs/appkit-fixture-workflow.md) covers
  SDK-built regression fixtures.
- [AGENTS.md](AGENTS.md) holds Darling's engineering
  rules (clean room, provenance, tests), which Oriel follows.

## License

GNU GPL 3.0 ([LICENSE](LICENSE)), like Darling; submodules may use other
licenses. See [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).
