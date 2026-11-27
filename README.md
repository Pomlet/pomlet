# Oriel

Oriel runs Microsoft Word for Mac on Linux. It is a fork of
[Darling](https://github.com/darlinghq/darling) packaged as a Podman container,
plus a launcher (`oriel`) and native sign-in helpers. It is self-distributed and
not affiliated with the Darling project.

## Status

Not usable end to end yet. Word starts, opens documents and draws its windows,
but typing does not reach the document, and sign-in, licence activation and
saving are unverified. Tested only with Word for Mac 16.113.4 on x86_64.
[docs/word-compatibility.md](docs/word-compatibility.md) has the current diagnosis.

## Requirements

- x86_64 Linux with Podman
- A Wayland compositor or an X11 display (`WAYLAND_DISPLAY` or `DISPLAY`). Word
  uses Wayland when it can; set `DARLING_APPKIT_BACKEND=x11` to use Xwayland,
  where sign-in pages embed in Word's window instead of opening their own
- Nix, for the launcher and its sign-in helpers
- The Word for Mac installer `.pkg`, downloaded from Microsoft
- Until a runtime image is published: Just and a few hours to build Darling

## Quick start

Install the launcher and set up Word in one step:

```nu
nix profile install https://github.com/pomlet/pomlet.git
oriel setup --pkg ~/Downloads/Microsoft_Word_Installer.pkg
```

`setup` pulls the runtime image if `localhost/oriel-runtime:latest` is
missing. No image is published yet, so the pull fails and you build the image
locally first. This compiles Darling in a container:

```nu
git clone --recurse-submodules https://github.com/pomlet/pomlet.git
cd oriel
just build-image
just build
just runtime-image
```

`setup --pkg` creates the container `oriel` (4 CPUs, 6 GiB) and the volume
`oriel-prefix`, shares your home directory so Word can open files from it,
creates a keychain so Word keeps its sign-in, installs the `.pkg` and adds Word
to the application menu and the file associations for Word documents. Use
`--share DIR` to share more directories and `--cpus`/`--memory` to change the
limits. Without `--pkg`, run `oriel install PKG` and `oriel desktop` later.
`oriel doctor` checks each part.

To run without Podman, set up a Darling installed on the host instead:

```nu
just build
just darling-nix
oriel setup --host --darling build/runtime-nix/darling/bin/darling --pkg ~/Downloads/Microsoft_Word_Installer.pkg
```

The prefix is `~/.local/share/oriel/prefix` unless `--prefix DIR` names
another, and applications see the host's files directly. A `darling` that is
not setuid root runs in a user namespace of yours, so the host needs
unprivileged user namespaces. There are no resource limits.

Start an application from the application menu, or open a document in the
application that owns its type; `--app` picks one by name:

```nu
oriel open ~/report.docx
oriel open --app Word
```

Links for the URL schemes an application declares, such as `ms-word:`, open in
it as well.

The first launch can take over a minute. Sign in from Word itself; the page
opens in a separate web-view window. You enter your credentials there; Oriel
does not read or log them, and the keychain keeps the sign-in
([docs/sign-in.md](docs/sign-in.md)). `oriel stop` quits Word.

In a checkout, `just oriel-package` builds the same launcher as `./result`, and
`just oriel <command>` runs it from the source without the sign-in helpers.

## Configuration

The launcher reads `~/.config/oriel/word.json`, which `setup` writes. Optional
`word` keys:

- `executable`: the Word binary inside the prefix, when several are installed
- `workspace`: on Hyprland, the workspace for Word's windows (for example
  `oriel` or `special:oriel`); unset leaves placement to the desktop

Logs and browser storage are in `~/.local/state/oriel`.

## Uninstall

```nu
oriel uninstall
```

This removes the container, the desktop entry and the profile after asking.
It keeps the `oriel-prefix` volume, which holds Word, its account data and
documents saved inside the prefix, and `~/.local/state/oriel`, which holds the
keychain unlock state, so a later `oriel setup` reuses them. `--purge` removes
both as well (with `--host`, the prefix directory instead of the volume);
`--yes` skips the question. The image and the launcher stay:

```nu
podman rmi localhost/oriel-runtime:latest
nix profile list
nix profile remove NAME
```

## Development

- `just --list` groups recipes into launcher, build, word-dev and test.
- `just release VERSION` builds the runtime image and prints the push command;
  pin the pushed digest as `RELEASE_IMAGE` in
  `src/native/launcher/src/setup.rs`. `oriel setup
  --remote-image REF` pulls another image.
- [docs/word-compatibility.md](docs/word-compatibility.md) is the Word
  investigation checkpoint; `just word-handoff` prints it with live state.
- [docs/appkit-fixture-workflow.md](docs/appkit-fixture-workflow.md) covers
  SDK-built regression fixtures.
- [AGENTS.md](AGENTS.md) holds Darling's engineering
  rules (clean room, provenance, tests), which Oriel follows.

## License

GNU GPL 3.0 ([LICENSE](LICENSE)), like Darling; submodules may use other
licenses. See [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).
