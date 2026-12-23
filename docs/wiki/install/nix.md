---
title: Install Pomlet on Nix
sidebar:
  label: Nix
---

## Requirements

- An x86_64 PC. Pomlet doesn't run on ARM.
- Unprivileged user namespaces, which most distributions allow by default. Without them Pomlet still runs, with less
  isolation; see [Troubleshooting](/wiki/troubleshooting/#user-namespaces).
- A Wayland or X11 desktop session.
- Nix with flakes enabled. Without them, add `--extra-experimental-features 'nix-command flakes'` to the `nix`
  commands.

## Install

```
nix profile install github:pomlet/pomlet
```

The package installs the `pomlet` command together with Darling.

## First start

Your first `pomlet install` creates your prefix in
`~/.local/share/pomlet/prefix`. Pomlet runs the packaged Darling, whose macOS system stays read-only; your
applications, their settings and everything else you change live in the prefix.

Install a macOS application from its `.pkg` or `.dmg` by double-clicking it in your file manager, or run:

```
pomlet install ~/Downloads/App.pkg
```

Installed applications appear in your desktop's application menu.

## Update

```
nix profile upgrade --all
```

## Uninstall

```
nix profile remove pomlet
```

Your prefix in `~/.local/share/pomlet/prefix` stays, with your applications and their data. Run
`pomlet remove App` before removing the package to delete an application and its menu entries. To delete the
prefix and Pomlet's state afterwards (Darling leaves some directories in the prefix read-only):

```
chmod -R u+w ~/.local/share/pomlet
rm -rf ~/.local/share/pomlet ~/.local/state/pomlet
```

## Troubleshooting

On NixOS, applications need a desktop session with `XDG_RUNTIME_DIR` set, which graphical logins provide.

For anything else, run `pomlet doctor` and see [Troubleshooting](/wiki/troubleshooting/).
